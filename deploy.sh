#!/bin/bash
set -e

# ==============================
# CONFIG
# ==============================

ACTION=$1
PROJECT_ID=$2

REGION="us-central1"
ZONE="us-central1-a"
CLUSTER_NAME="football-cluster"
REPO_NAME="football-repo"

if [ -z "$ACTION" ] || [ -z "$PROJECT_ID" ]; then
  echo "Usage: ./deploy.sh [deploy|destroy] PROJECT_ID"
  exit 1
fi

# ==============================
# CHECK DEPENDENCIES
# ==============================

for cmd in gcloud terraform docker kubectl; do
  if ! command -v $cmd &> /dev/null; then
    echo "Error: $cmd is not installed."
    exit 1
  fi
done

# ==============================
# AUTH + PROJECT SETUP
# ==============================

gcloud config set project $PROJECT_ID

# ==============================
# DESTROY MODE
# ==============================

if [ "$ACTION" == "destroy" ]; then
  echo "Deleting Kubernetes resources..."
  gcloud container clusters get-credentials $CLUSTER_NAME --zone $ZONE || true
  kubectl delete -f k8s/deployment.yaml --ignore-not-found || true

  echo "Destroying Terraform infrastructure..."
  cd infra
  terraform destroy -auto-approve
  cd ..

  echo "Destroyed successfully!"
  exit 0
fi

# ==============================
# DEPLOY MODE
# ==============================

# Ensure GKE has permission to pull images from Artifact Registry
echo "Ensuring GKE node permissions..."
PROJECT_NUMBER=$(gcloud projects describe $PROJECT_ID --format='value(projectNumber)')
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:${PROJECT_NUMBER}-compute@developer.gserviceaccount.com" \
    --role="roles/artifactregistry.reader" --quiet || true

echo "Authenticating Docker..."
gcloud auth configure-docker ${REGION}-docker.pkg.dev -q

# ==============================
# Terraform apply
# ==============================

echo "Applying Terraform..."
cd infra
terraform init -input=false
terraform apply -auto-approve
REDIS_IP=$(terraform output -raw redis_ip)
cd ..

# ==============================
# Docker build & push
# ==============================

WEB_TAG="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO_NAME}/web:v1"
FETCHER_TAG="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO_NAME}/fetcher:v1"

# We use --no-cache to ensure the AMD64 manifest is clean when building from M-series Macs
echo "Building & pushing Web image (AMD64)..."
docker buildx build --platform linux/amd64 -t "$WEB_TAG" ./services/web --push --no-cache

echo "Building & pushing Fetcher image (AMD64)..."
docker buildx build --platform linux/amd64 -t "$FETCHER_TAG" ./services/fetcher --push --no-cache

# ==============================
# Connect to GKE
# ==============================

gcloud container clusters get-credentials $CLUSTER_NAME --zone $ZONE

# ==============================
# Kubernetes secret
# ==============================

if ! kubectl get secret football-secrets &>/dev/null; then
  if [ -z "$FOOTBALL_API_KEY" ]; then
    echo "Error: Set FOOTBALL_API_KEY before running."
    echo "export FOOTBALL_API_KEY='your_api_key_here'"
    exit 1
  fi
  kubectl create secret generic football-secrets --from-literal=api-key="$FOOTBALL_API_KEY"
fi

# ==============================
# Deploy Kubernetes
# ==============================

TEMP_FILE="k8s/deployment-temp.yaml"
# Ensure we use the correct Redis IP and update the deployment
sed "s|\[REDIS_IP\]|$REDIS_IP|g" k8s/deployment.yaml > $TEMP_FILE
kubectl apply -f $TEMP_FILE

# Force a rollout to ensure the fresh AMD64 images are pulled immediately
kubectl rollout restart deployment football-web
kubectl rollout restart deployment football-fetcher

# ==============================
# Output LoadBalancer IP
# ==============================

echo "Waiting for LoadBalancer IP..."
for i in {1..12}; do
  EXTERNAL_IP=$(kubectl get svc football-service -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null)
  if [ -n "$EXTERNAL_IP" ]; then
    break
  fi
  echo -n "."
  sleep 10
done

echo ""
if [ -z "$EXTERNAL_IP" ]; then
  echo "LoadBalancer still provisioning. Check later with: kubectl get svc football-service"
else
  echo "Live App URL: http://$EXTERNAL_IP"
fi