#!/usr/bin/env bash
# start-infra.sh - bring up Floci + Terraform infra (S3 backend, EKS, RDS, Argo CD)
# Usage:
#   ./start-infra.sh            # start everything
#   EKS_TARGETS="module.eks" ./start-infra.sh   # phase-1 apply only these targets first
set -euo pipefail

# ---------- Config (override via env vars) ----------
FLOCI_DIR="${FLOCI_DIR:-$HOME/Desktop/M2_SITBD/ethical_hackin/project/floki_installation}"
TF_DIR="${TF_DIR:-$(pwd)}"
VAR_FILE="${VAR_FILE:-local.tfvars}"              # resolved relative to TF_DIR
FLOCI_PORT="${FLOCI_PORT:-4566}"
ENDPOINT="http://localhost:${FLOCI_PORT}"

STATE_BUCKET="${STATE_BUCKET:-backend2you-terraform-state}"
LOCK_TABLE="${LOCK_TABLE:-}"                      # set to e.g. terraform-locks if the backend uses DynamoDB locking

EKS_CONTAINER="${EKS_CONTAINER:-floci-aws-eks-dev-eks}"
EKS_HOST_PORT="${EKS_HOST_PORT:-6500}"            # host port mapped to 6443
KUBECONFIG_PATH="${KUBECONFIG_PATH:-$HOME/.kube/floci-dev-eks.yaml}"

HELM_RELEASE="${HELM_RELEASE:-argocd}"
HELM_NAMESPACE="${HELM_NAMESPACE:-argocd}"

# Space-separated list, e.g. "module.eks module.vpc". Needed because the
# kubernetes/helm providers need the cluster (and kubeconfig) to exist first.
EKS_TARGETS="${EKS_TARGETS:-}"

# ---------- Dummy AWS creds for the emulator ----------
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
unset AWS_SESSION_TOKEN AWS_PROFILE

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
aws_local() { aws --endpoint-url "$ENDPOINT" "$@"; }

# ---------- 1. Start Floci ----------
log "Starting Floci"
cd "$FLOCI_DIR"
docker compose up -d

# ---------- 2. Wait for the Floci endpoint ----------
log "Waiting for Floci at $ENDPOINT"
for i in $(seq 1 60); do
  if aws_local s3 ls >/dev/null 2>&1; then
    echo "Floci is up."
    break
  fi
  [ "$i" -eq 60 ] && { echo "Floci did not become ready in time"; exit 1; }
  sleep 2
done

# ---------- 3. Terraform state backend ----------
log "Ensuring state bucket s3://$STATE_BUCKET exists"
if ! aws_local s3api head-bucket --bucket "$STATE_BUCKET" 2>/dev/null; then
  aws_local s3 mb "s3://$STATE_BUCKET"
else
  echo "Bucket already exists."
fi

if [ -n "$LOCK_TABLE" ]; then
  log "Ensuring DynamoDB lock table $LOCK_TABLE exists"
  if ! aws_local dynamodb describe-table --table-name "$LOCK_TABLE" >/dev/null 2>&1; then
    aws_local dynamodb create-table \
      --table-name "$LOCK_TABLE" \
      --attribute-definitions AttributeName=LockID,AttributeType=S \
      --key-schema AttributeName=LockID,KeyType=HASH \
      --billing-mode PAY_PER_REQUEST >/dev/null
  fi
fi

# ---------- 4. Terraform init ----------
log "terraform init"
cd "$TF_DIR"
terraform init -reconfigure

# ---------- 5. Phase 1: create the cluster first ----------
if [ -n "$EKS_TARGETS" ]; then
  log "Phase 1: terraform apply (targets: $EKS_TARGETS)"
  target_args=()
  for t in $EKS_TARGETS; do target_args+=("-target=$t"); done
  terraform apply -auto-approve --var-file="$VAR_FILE" "${target_args[@]}"
fi

# ---------- 6. Fetch kubeconfig from the k3s container ----------
if docker ps --format '{{.Names}}' | grep -qx "$EKS_CONTAINER"; then
  log "Fetching kubeconfig from $EKS_CONTAINER"
  mkdir -p "$(dirname "$KUBECONFIG_PATH")"

  for i in $(seq 1 60); do
    if docker exec "$EKS_CONTAINER" test -f /etc/rancher/k3s/k3s.yaml 2>/dev/null; then
      break
    fi
    [ "$i" -eq 60 ] && { echo "k3s.yaml never appeared in $EKS_CONTAINER"; exit 1; }
    sleep 2
  done

  docker exec "$EKS_CONTAINER" cat /etc/rancher/k3s/k3s.yaml \
    | sed "s|https://127.0.0.1:6443|https://127.0.0.1:${EKS_HOST_PORT}|" \
    > "$KUBECONFIG_PATH"
  chmod 600 "$KUBECONFIG_PATH"
  export KUBECONFIG="$KUBECONFIG_PATH"

  log "Waiting for node to be Ready"
  kubectl wait --for=condition=Ready node --all --timeout=300s

  # Clean up a stale/failed Helm release (fixes "cannot re-use a name that is still in use")
  if helm status "$HELM_RELEASE" -n "$HELM_NAMESPACE" >/dev/null 2>&1; then
    status="$(helm status "$HELM_RELEASE" -n "$HELM_NAMESPACE" -o json | jq -r '.info.status')"
    if [ "$status" != "deployed" ]; then
      log "Removing stale Helm release $HELM_RELEASE (status: $status)"
      helm uninstall "$HELM_RELEASE" -n "$HELM_NAMESPACE" --no-hooks || true
    fi
  fi
else
  echo "Container $EKS_CONTAINER is not running."
  echo "Set EKS_TARGETS (e.g. EKS_TARGETS=\"module.eks\") so the cluster is created before the full apply."
  exit 1
fi

# ---------- 7. Phase 2: full apply ----------
log "Phase 2: terraform apply (full)"
terraform apply -auto-approve --var-file="$VAR_FILE"

log "Done"
aws_local rds describe-db-instances \
  --query 'DBInstances[].[DBInstanceIdentifier,DBInstanceStatus,Endpoint.Port]' --output table || true
kubectl get pods -A || true
