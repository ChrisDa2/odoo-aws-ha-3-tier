#!/bin/bash
# =============================================================================
# user-data.sh - Provisioning of an Odoo instance (Amazon Linux 2023)
#
# Used on the Bastion Host (odoo-bh). The "odoo-az" AMI consumed by the Auto
# Scaling Group's Launch Template is then built from that instance.
#
# What it does:
#   1. Installs Docker and the EFS utilities
#   2. Installs Docker Compose v2 (Docker CLI plugin)
#   3. Mounts the shared EFS file system at /mnt/odoo-data (persisted in /etc/fstab)
#   4. Reads the secrets from SSM Parameter Store (instance IAM role)
#   5. Generates odoo.conf and docker-compose.yml
#   6. Starts the Odoo container (host port 80 -> container port 8069)
#
# BEFORE USING IT replace the <...> placeholders in the variables section.
# Do not hard-code credentials here: they are read from Parameter Store.
# Requirement: instance profile allowing ssm:GetParameter on /odoo/prod/*
# =============================================================================
set -euo pipefail

# --- Variables to customise --------------------------------------------------
AWS_REGION="us-east-1"

EFS_DNS="<EFS_ID>.efs.${AWS_REGION}.amazonaws.com"   # e.g. fs-0123456789abcdef0
EFS_MOUNT="/mnt/odoo-data"
APP_DIR="/home/ec2-user/odoo-pilot"

DB_HOST="<RDS_ENDPOINT>"                              # RDS PostgreSQL endpoint
DB_PORT="5432"
DB_NAME="odoo"

SSM_DB_USER="/odoo/prod/db_user"
SSM_DB_PASSWORD="/odoo/prod/db_password"
SSM_ADMIN_PASSWD="/odoo/prod/admin_passwd"

ODOO_IMAGE="odoo:19.0"
# -----------------------------------------------------------------------------

# 1. Base system
dnf update -y
dnf install -y docker amazon-efs-utils
systemctl enable --now docker
usermod -aG docker ec2-user

# 2. Docker Compose v2 (pin a specific version in production)
mkdir -p /usr/local/lib/docker/cli-plugins/
if [ ! -x /usr/local/lib/docker/cli-plugins/docker-compose ]; then
  curl -SL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 \
    -o /usr/local/lib/docker/cli-plugins/docker-compose
  chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
fi

# 3. EFS mount (NFS v4.1)
mkdir -p "${EFS_MOUNT}"

if ! mountpoint -q "${EFS_MOUNT}"; then
  mount -t nfs4 -o nfsvers=4.1,rsize=1048576,wsize=1048576,hard,timeo=600,retrans=2,noresvport \
    "${EFS_DNS}:/" "${EFS_MOUNT}"
fi

grep -q "^${EFS_DNS}:/ ${EFS_MOUNT} " /etc/fstab || \
echo "${EFS_DNS}:/ ${EFS_MOUNT} nfs4 nfsvers=4.1,rsize=1048576,wsize=1048576,hard,timeo=600,retrans=2,noresvport,_netdev 0 0" >> /etc/fstab

# 4. Permissions for the container's 'odoo' user (UID/GID 101)
chown -R 101:101 "${EFS_MOUNT}"
chmod -R 775 "${EFS_MOUNT}"

# 5. Secrets from Parameter Store (never written into the script)
get_param() {
  aws ssm get-parameter \
    --region "${AWS_REGION}" \
    --name "$1" \
    --with-decryption \
    --query 'Parameter.Value' \
    --output text
}
DB_USER="$(get_param "${SSM_DB_USER}")"
DB_PASSWORD="$(get_param "${SSM_DB_PASSWORD}")"
ADMIN_PASSWD="$(get_param "${SSM_ADMIN_PASSWD}")"

# 6. Working directory
mkdir -p "${APP_DIR}"
cd "${APP_DIR}"

# 7. Odoo configuration (proxy_mode is required behind the ALB)
cat > odoo.conf <<CONF
[options]
admin_passwd = ${ADMIN_PASSWD}
db_host = ${DB_HOST}
db_user = ${DB_USER}
db_password = ${DB_PASSWORD}
db_port = ${DB_PORT}
db_name = ${DB_NAME}
http_port = 8069
http_interface = 0.0.0.0
proxy_mode = True
list_db = False
data_dir = /var/lib/odoo
CONF

# Proposed improvement: restrict to 640 (root:101) since the file holds secrets
chmod 644 odoo.conf

# 8. Docker Compose
cat > docker-compose.yml <<COMPOSE
services:
  odoo:
    image: ${ODOO_IMAGE}
    container_name: odoo_piloto
    ports:
      - "80:8069"
    volumes:
      - ${EFS_MOUNT}:/var/lib/odoo
      - ./odoo.conf:/etc/odoo/odoo.conf:ro
    restart: always
COMPOSE

# 9. Start Odoo
docker compose pull
docker compose up -d

# 10. Final permissions
chown -R ec2-user:ec2-user "${APP_DIR}"
