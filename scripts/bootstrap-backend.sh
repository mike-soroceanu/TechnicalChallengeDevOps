#!/usr/bin/env bash
# Creates the Azure backend for Terraform remote state (idempotent).
set -euo pipefail

LOCATION="northeurope"
RG="rg-tfstate"
CONTAINER="tfstate"
ENV_FILE=".env"

# Reuse existing storage account name if .env exists, else generate a new one.
if [[ -f "$ENV_FILE" ]] && grep -q '^TF_BACKEND_STORAGE_ACCOUNT=' "$ENV_FILE"; then
  SA=$(grep '^TF_BACKEND_STORAGE_ACCOUNT=' "$ENV_FILE" | cut -d= -f2)
else
  SA="sttfstate$(tr -dc 'a-f0-9' </dev/urandom | head -c 8)"
fi

az group create -n "$RG" -l "$LOCATION" -o none

az storage account create -n "$SA" -g "$RG" -l "$LOCATION" \
  --sku Standard_LRS --kind StorageV2 \
  --min-tls-version TLS1_2 --allow-blob-public-access false \
  -o none

az storage account blob-service-properties update \
  --account-name "$SA" -g "$RG" --enable-versioning true -o none

az storage container create -n "$CONTAINER" --account-name "$SA" \
  --auth-mode login -o none

cat > "$ENV_FILE" <<EOF
ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
TF_BACKEND_RESOURCE_GROUP=$RG
TF_BACKEND_STORAGE_ACCOUNT=$SA
TF_BACKEND_CONTAINER=$CONTAINER
AZURE_LOCATION=$LOCATION
EOF

echo "Done. Backend: $SA in $RG. Values written to $ENV_FILE."
