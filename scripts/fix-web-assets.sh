#!/bin/bash
# =============================================================================
# fix-web-assets.sh - Regenerate Odoo web assets
#
# Use it if the UI looks broken (CSS/JS not loading). It deletes the compiled
# assets from ir_attachment and forces their regeneration by updating the
# 'web' module. Run it on an instance where the odoo_piloto container runs.
# =============================================================================
set -euo pipefail

docker exec -i odoo_piloto odoo shell -c /etc/odoo/odoo.conf -d odoo <<'PY'
env.cr.execute("DELETE FROM ir_attachment WHERE url LIKE '/web/assets/%'")
env.cr.commit()
print("Web assets deleted")
PY

docker exec -i odoo_piloto odoo -c /etc/odoo/odoo.conf -d odoo -u web --stop-after-init
docker restart odoo_piloto
