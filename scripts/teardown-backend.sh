#!/usr/bin/env bash
# Destroys the Terraform state backend. Requires typed confirmation.
set -euo pipefail

[[ -f .env ]] || { echo ".env not found, nothing to tear down."; exit 1; }
source .env

read -r -p "Type '$TF_BACKEND_RESOURCE_GROUP' to confirm deletion: " CONFIRM
[[ "$CONFIRM" == "$TF_BACKEND_RESOURCE_GROUP" ]] || { echo "Aborted."; exit 1; }

az group delete -n "$TF_BACKEND_RESOURCE_GROUP" --yes --no-wait
rm -f .env
echo "Teardown initiated (running async)."
