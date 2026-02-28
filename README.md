# Football API Microservices

A cloud‑native application that fetches live football scores from the [API-Football](https://www.api-football.com/) service and exposes them through a simple Flask API. The system is built with microservices, runs on Google Kubernetes Engine (GKE), uses Memorystore (Redis) for caching, and is deployed via Terraform and a bash script.

## Architecture

- **Web Service** (Flask) – Serves the live scores from Redis via a REST endpoint (`/`).
- **Fetcher Service** (Python) – Periodically polls the external football API and stores the response in Redis.
- **Redis** (Memorystore) – Acts as a cache and communication channel between the fetcher and the web service.
- **Kubernetes** – Runs both services with multiple replicas for the web tier and manages secrets.
- **Terraform** – Provisions GKE cluster, Memorystore instance, and Artifact Registry.
- **Deploy Script** – Automates the entire build/push/deploy process.

## Architecture Diagram

![Football Microservices Architecture](architecture.png)

## Prerequisites

Make sure the following tools are installed and configured:

- [Google Cloud SDK](https://cloud.google.com/sdk) (`gcloud`)
- [Terraform](https://www.terraform.io/downloads) (≥ 1.0)
- [Docker](https://docs.docker.com/get-docker/) (with Buildx support)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- A Google Cloud project with billing enabled

You also need an API key from [API-Football](https://www.api-football.com/).  
Set it as an environment variable before deploying:

```bash
export FOOTBALL_API_KEY='your_api_key_here'
```


## Project Structure
```bash
├── deploy.sh                  # Main deployment/destruction script
├── infra/                     # Terraform configuration
│   └── main.tf
├── k8s/                       # Kubernetes manifests
│   └── deployment.yaml
├── services/
│   ├── web/                   # Flask web service
│   │   ├── app.py
│   │   ├── Dockerfile
│   │   └── requirements.txt
│   └── fetcher/               # Background fetcher service
│       ├── app.py
│       ├── Dockerfile
│       └── requirements.txt
└── README.md
```
## Deployment

- Clone the repository and navigate to its root.
- Ensure you are authenticated with Google Cloud:
````bash
gcloud auth login
gcloud config set project YOUR_PROJECT_ID
````
- Run the deploy script with your project ID:
````bash
./deploy.sh deploy YOUR_PROJECT_ID
````
The script will:
    1. Enable required APIs
    2. Run Terraform to create the GKE cluster, Redis instance, and Artifact Registry
    3. Build and push Docker images (AMD64) to Artifact Registry
    4. Connect to the cluster
    5. Create a Kubernetes secret with your API key
    6. Deploy the services and wait for the LoadBalancer IP

Access the application – after deployment, the script outputs the external IP. Open http://<EXTERNAL_IP> in your browser to see the live scores.

## Destroying Resources

To tear down all resources and avoid ongoing costs:
```bash
./deploy.sh destroy YOUR_PROJECT_ID
```

## Notes

- The deploy script uses docker buildx to ensure images are built for linux/amd64, which is required for GKE nodes.
- The Redis IP is automatically injected into the Kubernetes deployment via sed.
- The web service includes readiness and liveness probes for robust rolling updates.
- The fetcher implements exponential backoff when the external API is unavailable.