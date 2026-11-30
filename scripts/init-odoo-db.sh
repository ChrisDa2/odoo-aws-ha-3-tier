#!/bin/bash
# =============================================================================
# init-odoo-db.sh - Odoo database initialisation (first run only)
#
# Run ONCE from the Bastion Host (odoo-bh), before creating the AMI, with the
# odoo_piloto container already running. It creates the base module tables in
# the shared RDS instance; every other replica reuses that database.
# =============================================================================
set -euo pipefail

docker exec -i odoo_piloto odoo \
  -c /etc/odoo/odoo.conf \
  -d odoo \
  -i base \
  --without-demo=all \
  --stop-after-init
