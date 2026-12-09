#!/usr/bin/env bash
# Consegue 1 VM Always Free Micro (VM.Standard.E2.1.Micro, x86, Ubuntu 24.04).
# Independente do robô da A1. Saída 0 = Micro pronta (para de tentar). Saída 1 = tenta de novo.
set -uo pipefail

NOME="vm-micro"
SHAPE="VM.Standard.E2.1.Micro"
COMPARTIMENTO="$OCI_TENANCY_OCID"

# 1. Já existe Micro na conta? Nunca cria outra.
VM_ID=$(oci compute instance list --compartment-id "$COMPARTIMENTO" --all \
  --query "data[?shape=='$SHAPE' && \"lifecycle-state\"!='TERMINATED' && \"lifecycle-state\"!='TERMINATING'] | [0].id" \
  --raw-output)
if [ -n "$VM_ID" ] && [ "$VM_ID" != "null" ]; then
  echo "Micro já existe ($VM_ID). Nada a fazer."
  exit 0
fi

# 2. Imagem mais recente do Ubuntu 24.04 (x86) compatível com a Micro.
IMAGEM=$(oci compute image list --compartment-id "$COMPARTIMENTO" \
  --operating-system "Canonical Ubuntu" --operating-system-version "24.04" \
  --shape "$SHAPE" --sort-by TIMECREATED --sort-order DESC --limit 1 \
  --query 'data[0].id' --raw-output)
if [ -z "$IMAGEM" ] || [ "$IMAGEM" = "null" ]; then
  echo "Imagem Ubuntu 24.04 para Micro não encontrada."
  exit 1
fi

echo "$SSH_PUBLIC_KEY" > /tmp/chave.pub

for AD in $(oci iam availability-domain list --compartment-id "$COMPARTIMENTO" --query 'data[].name' --raw-output | tr -d '[]",'); do
  echo "Tentando Micro em $AD..."
  if SAIDA=$(oci compute instance launch \
      --compartment-id "$COMPARTIMENTO" \
      --availability-domain "$AD" \
      --display-name "$NOME" \
      --shape "$SHAPE" \
      --image-id "$IMAGEM" \
      --subnet-id "$OCI_SUBNET_ID" \
      --assign-public-ip true \
      --ssh-authorized-keys-file /tmp/chave.pub 2>&1); then
    echo "VM Micro criada com sucesso!"
    exit 0
  fi
  echo "$SAIDA" | grep -oE '"message": "[^"]*"' | head -1
  sleep 30
done

echo "Sem capacidade agora. Nova tentativa no próximo ciclo."
exit 1
