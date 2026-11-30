#!/bin/bash
# =============================================================================
# create-ssm-parameters.sh - Creates the 3 parameters read by user-data.sh
#
# They are created as SecureString (KMS-encrypted). The values are NOT in the
# script: they are prompted for without echo. Run with valid AWS credentials.
#
# Usage:  ./create-ssm-parameters.sh
# =============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-us-east-1}"
PREFIX="/odoo/prod"

read -r  -p "PostgreSQL user (db_user): " DB_USER
read -r -s -p "PostgreSQL password (db_password): " DB_PASSWORD; echo
read -r -s -p "Odoo master password (admin_passwd): " ADMIN_PASSWD; echo

put() {
  aws ssm put-parameter \
    --region "${AWS_REGION}" \
    --name "$1" \
    --value "$2" \
    --type SecureString \
    --tier Standard \
    --overwrite >/dev/null
  echo "OK  $1"
}

put "${PREFIX}/db_user"      "${DB_USER}"
put "${PREFIX}/db_password"  "${DB_PASSWORD}"
put "${PREFIX}/admin_passwd" "${ADMIN_PASSWD}"
