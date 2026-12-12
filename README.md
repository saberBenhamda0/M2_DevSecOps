# 🚀 Monolithic DevOps Project

A comprehensive **GitOps-based DevSecOps infrastructure** for the `backend-manga2you` application, featuring dual CI/CD pipelines, a minimal production Kubernetes deployment, secrets management via HashiCorp Vault, and observability.

---

## 📋 Table of Contents

- [Project Overview](#-project-overview)
- [Architecture](#-architecture)
- [Technology Stack](#-technology-stack)
- [Project Structure](#-project-structure)
- [CI/CD Pipelines](#-cicd-pipelines)
- [Infrastructure Components](#-infrastructure-components)
- [Environment Management](#-environment-management)
- [Secrets Management (Vault)](#-secrets-management-vault)
- [Monitoring & Observability](#-monitoring--observability)
- [Security Features](#-security-features)
- [Getting Started](#-getting-started)
- [Configuration](#-configuration)

---

## 🎯 Project Overview

This project implements a complete **end-to-end DevSecOps platform** for the containerized FastAPI backend. It leverages:

- **Dual CI/CD Pipelines** — A DevSecOps pipeline for building, scanning, and deploying, and a GitOps pipeline for validating Kubernetes manifests
- **GitOps** for declarative, version-controlled deployments via ArgoCD
- **Production Kubernetes resources** applied from one manifest in the `prod` namespace
- **Terraform** for AWS infrastructure provisioning (VPC, EKS, IAM)
- **HashiCorp Vault** for Kubernetes-native secrets management
- **Prometheus, Loki & Grafana** for metrics, logging, alerting, and dashboards (4xx/5xx tracking)
- **Jenkins** with Docker-Compose and dedicated agents per pipeline

---

## 🏗 Architecture

```mermaid
flowchart TB
    subgraph "Developer Workflow"
        DEV[Developer] -->|Push Code| GH_APP[GitHub - App Repo]
        DEV -->|Push Manifests| GH_OPS[GitHub - DevOps Repo]
    end

    subgraph "CI/CD Pipelines"
        GH_APP -->|Trigger| JEN_DEV["Jenkins<br/>DevSecOps Pipeline<br/>(first-agents)"]
        GH_OPS -->|Trigger| JEN_GIT["Jenkins<br/>GitOps Pipeline<br/>(gitops-agent)"]
        JEN_DEV -->|Build & Scan| DOCK[Docker Image]
        DOCK -->|Push| DHB[Docker Hub]
        JEN_DEV -->|Update Manifests| GH_OPS
        JEN_GIT -->|Validate| VALID["YAML Lint<br/>Kubeconform<br/>Gitleaks<br/>Kube-Linter"]
    end

    subgraph "GitOps - ArgoCD"
        GH_OPS -->|Watch| ARGO[ArgoCD]
        ARGO -->|Sync| K8S
    end

    subgraph "AWS Cloud"
        subgraph "EKS Cluster"
            K8S[Kubernetes]
            subgraph "Namespaces"
                PROD_NS[prod]
                MON_NS[monitoring]
                VAULT_NS[vault]
            end
        end
    end

    subgraph "Secrets Management"
        VAULT[HashiCorp Vault] -->|Inject Secrets| K8S
    end

    subgraph "Observability Stack"
        PROM[Prometheus] -->|Scrape Metrics| K8S
        LOKI[Loki + Promtail] -->|Collect Logs| K8S
        GRAF[Grafana] -->|Dashboards & Alerts| PROM
        GRAF -->|Log Dashboard| LOKI
    end

    subgraph "Notifications"
        S["Slack<br/>#all-manga2you"]
    end

    JEN_DEV --> S
```

---

## 🛠 Technology Stack

| Category | Technology | Version | Purpose |
|----------|------------|---------|---------|
| **Cloud Provider** | AWS | - | Cloud infrastructure |
| **Container Orchestration** | Amazon EKS | - | Managed Kubernetes |
| **GitOps** | ArgoCD | 9.2.2 | Continuous Deployment |
| **IaC** | Terraform | - | Infrastructure provisioning |
| **Configuration** | Kubernetes YAML | - | Production workload resources |
| **Monitoring** | Prometheus | 65.8.1 (kube-prometheus-stack) | Metrics collection & alerting |
| **Logging** | Loki Stack | 2.10.3 | Log aggregation |
| **Visualization** | Grafana | latest | Dashboards for metrics, logs, 4xx/5xx codes |
| **Secrets** | HashiCorp Vault | 0.32.0 | Kubernetes-native secrets management |
| **CI Server** | Jenkins | 2.414.2 | Continuous Integration (Docker-Compose) |
| **Container Runtime** | Docker | - | Containerization |
| **Security Scanning** | Trivy, Snyk, Semgrep | Latest | Vulnerability scanning |
| **Manifest Validation** | yamllint, kubeconform, kube-linter, gitleaks | Latest | GitOps manifest quality gates |
| **Ingress** | NGINX Ingress Controller | - | Production traffic routing |

---

## 📂 Project Structure

```
devops_project/
├── 📂 argocd/
│   └── applications/
│       ├── argocd-prod.yaml              # Production backend application
│       ├── argocd-observation.yaml       # Loki Stack (logging + Grafana)
│       ├── argocd-mimir.yaml             # kube-prometheus-stack (metrics)
│       └── argocd-falco.yaml             # Falco runtime security
│
├── 📂 infrastructure/
│   └── prod.yaml                         # Namespace, Deployment, Service, Ingress, HPA, NetworkPolicies
│
├── 📂 monitoring/
│   ├── loki-values.yaml                  # Loki + Promtail + Grafana Helm values
│   └── mimir-values.yaml                # kube-prometheus-stack Helm values
│
├── 📂 jenkins/
│   ├── docker-compose.yaml               # Jenkins server deployment
│   ├── devsecops-pipeline/
│   │   └── Jenkinsfile                   # DevSecOps CI pipeline (build, scan, deploy)
│   └── gitops-pipeline/
│       └── Jenkinsfile                   # GitOps validation pipeline (lint, validate)
│
├── 📂 dockerfiles/
│   ├── Dockerfile                        # Application Dockerfile
│   ├── devsecops-container/
│   │   └── Dockerfile                    # Jenkins agent: Trivy, Snyk, Semgrep, Maven, Docker
│   ├── gitops-cicd-container/
│   │   └── Dockerfile                    # Jenkins agent: yamllint, kubeconform, kustomize, gitleaks, kube-linter
│   └── cronjob-container/
│       └── Dockerfile                    # Log export container: logcli + aws-cli
│
├── 📂 terraform/
│   ├── main.tf                           # Main Terraform config (VPC, EKS, Helm releases)
│   ├── providers.tf                      # Provider definitions
│   ├── locals.tf                         # Local variables
│   ├── modules/
│   │   ├── vpc/                          # VPC module
│   │   ├── eks/                          # EKS cluster module
│   │   └── iam/                          # IAM roles and policies
│   │       ├── attachment/               # Policy attachments
│   │       ├── policy/                   # Custom policies
│   │       ├── role/                     # IAM roles
│   │       └── user/                     # IAM users
│   └── values/                           # Helm values for Terraform-managed releases
│
├── 📂 vault/
│   ├── vault-values.yaml                 # Vault Helm chart values
│   └── vault-init-configmap.yaml         # Init script: enable K8s auth, inject secrets
│
└── 📂 cleaning/                          # Cleanup scripts
```

---

## 🔄 CI/CD Pipelines

This project uses **two dedicated Jenkins pipelines**, each running on its own purpose-built agent.

### Pipeline 1: DevSecOps Pipeline

> **Agent:** `first-agents` (devsecops-container)
> **Trigger:** GitHub Push on the application repository

The DevSecOps pipeline handles building, security scanning, and deploying the application.

```mermaid
flowchart LR
    A["🔄 Checkout<br/>(SSH Git Clone)"] --> B["🏗️ Build & Test<br/>(Maven)"]
    
    B --> C["🔍 OCA Scan<br/>(Trivy FS)"]
    C --> D["🛡️ SAST Scan<br/>(Snyk Code)"]
    
    D --> E["📦 Build Image<br/>(Docker)"]
    E --> F["📤 Push Image<br/>(Docker Hub)"]
    
    F --> G["🔎 Get Current Tag<br/>(GitOps Repo)"]
    G --> H["⬆️ Promote Image<br/>(Update Dev & Staging YAML)"]
    
    H --> I["🚀 Deploy<br/>(Git Push → ArgoCD)"]
    
    I --> J["🔄 ArgoCD Sync<br/>+ Wait Healthy"]
    
    J --> K["🧪 Load Testing<br/>(k6 Job on Staging)"]
    
    K -->|❌ Failure| L["↩️ Rollback<br/>(Git Revert + ArgoCD Sync)"]
    K -->|✅ Success| M["🎉 Success"]
    
    M --> N["🔔 Slack Notification"]
    L --> N
```

| Stage | Tool | Description | Failure Action |
|-------|------|-------------|----------------|
| **Checkout** | Git + SSH | Clone source code from GitHub | — |
| **Build & Unit Tests** | Maven | `mvn clean install` — compile and run tests | Slack alert |
| **OCA Scan** | Trivy | Filesystem scan for HIGH/CRITICAL vulnerabilities | Slack alert |
| **SAST Scan** | Snyk | Static analysis with high severity threshold | Slack alert |
| **Build Image** | Docker | Build container image with build number tag | — |
| **Push to Docker Hub** | Docker | Tag and push image to registry | — |
| **Deploy** | Git | Update `deployment.yaml` with new image tag and push to DevOps repo | — |

### Pipeline 2: GitOps Validation Pipeline

> **Agent:** `gitops-agent` (gitops-cicd-container)
> **Trigger:** GitHub Push on the DevOps manifests repository

The GitOps pipeline validates all Kubernetes manifests and infrastructure-as-code before ArgoCD syncs changes.

```mermaid
flowchart LR
    A["🔄 Checkout"] --> B["📝 YAML Lint"]
    B --> C["📐 Schema Validation<br/>(kubeconform)"]
    C --> D["🔧 Kustomize<br/>Dry-run"]
    D --> E["🔑 Secret Detection<br/>(gitleaks)"]
    E --> F["🛡️ Security Scan<br/>(kube-linter)"]
```

| Stage | Tool | Description |
|-------|------|-------------|
| **YAML Lint** | yamllint | Validate YAML syntax across prod overlays |
| **Schema Validation** | kubeconform | Validate manifests against Kubernetes API schemas |
| **Kubernetes Validation** | kubeconform | Validate the production Kubernetes manifest |
| **Secret Detection** | gitleaks | Scan code and Git commit history for leaked secrets |
| **Security Scan** | kube-linter | Check manifests for security and best practice issues |

### Jenkins Agents (Dockerfiles)

| Agent | Base Image | Pre-installed Tools |
|-------|-----------|---------------------|
| **devsecops-container** | `jenkins/agent:latest` | Git, Maven, Docker, Python3, Node.js, Snyk CLI, Trivy, Semgrep |
| **gitops-cicd-container** | `ubuntu:22.04` | Git, Java 17, yamllint, kubeconform, kustomize, gitleaks, kube-linter |

### Jenkins Deployment

Jenkins runs via **Docker Compose** with the following setup:

```yaml
# jenkins/docker-compose.yaml
services:
  jenkins:
    image: myjenkins-blueocean:2.414.2
    ports: ["8080:8080"]
    volumes:
      - jenkins_volume:/var/jenkins_home
      - //./pipe/docker_engine:/var/run/docker.sock  # Windows
```

### Slack Notifications

| Event | Channel | Message |
|-------|---------|---------|
| **Pipeline Success** | `#all-manga2you` | ✅ Build success notification |
| **Pipeline Failure** | `#all-manga2you` | ❌ Build failure alert |
| **Trivy Scan Failure** | `#all-manga2you` | 🔴 Security vulnerability detected |
| **SAST Failure** | `#all-manga2you` | 🔴 SAST scan failed |
| **Unit Test Failure** | `#all-manga2you` | 🔴 Unit test failure alert |

---

## 🏛 Infrastructure Components

### AWS Infrastructure (Terraform)

| Component | Configuration | Description |
|-----------|---------------|-------------|
| **VPC** | CIDR: `10.0.0.0/16` | Isolated network for the cluster |
| **Public Subnets** | `10.0.1.0/24`, `10.0.2.0/24` | For load balancers and NAT |
| **Private Subnets** | `10.0.3.0/24`, `10.0.4.0/24` | For worker nodes |
| **Availability Zones** | `us-east-1a`, `us-east-1b` | High availability setup |
| **EKS Cluster** | Managed worker nodes | Container orchestration |

### Helm Releases (via Terraform)

| Release | Chart | Version | Namespace | Purpose |
|---------|-------|---------|-----------|---------|
| **Metrics Server** | metrics-server | v3.12.1 | kube-system | Enable HPA metrics |
| **Cluster Autoscaler** | cluster-autoscaler | v9.37.0 | kube-system | Node auto-scaling |
| **ArgoCD** | argo-cd | v9.2.2 | argocd | GitOps deployments |

### ArgoCD Applications

| Application | Chart/Source | Namespace | Purpose |
|------------|-------------|-----------|---------|
| **prod-backend-manga2you** | `infrastructure/prod.yaml` | prod | Backend application |
| **loki-stack** | loki-stack (Helm) | monitoring | Logging + Grafana |
| **prometheus** | kube-prometheus-stack (Helm) | monitoring | Metrics collection |
| **falco** | falco (Helm) | falco | Runtime security |

### GitOps Settings (ArgoCD)

| Setting | Value | Description |
|---------|-------|-------------|
| **Sync Policy** | Automated | Auto-sync on Git changes |
| **Self-Heal** | Enabled | Auto-fix drift from Git state |
| **Prune** | Enabled | Remove orphaned resources |
| **CreateNamespace** | True | Auto-create namespaces |

---

## 🌍 Environment Management

The application infrastructure is a single multi-document manifest. Apply it with:

```bash
kubectl apply -f infrastructure/prod.yaml
```

It creates the `prod` namespace and the backend Deployment, ClusterIP Service, NGINX Ingress, CPU-based HPA, and ingress/egress NetworkPolicies. The cluster must already have an NGINX Ingress Controller, a metrics API for HPA, and a CNI that enforces NetworkPolicies. Update the example Ingress hostname before exposing the service.

---

## 🔐 Secrets Management (Vault)

HashiCorp Vault is deployed via ArgoCD and integrates natively with Kubernetes:

### Architecture

1. **Vault Server** runs in dev mode in the `vault` namespace
2. **Kubernetes Auth** enabled — pods authenticate via ServiceAccount tokens
3. **KV-v2 Secret Engine** stores application secrets at `secret/backend-manga2you`
4. **Vault Agent Injector** injects secrets into pods as environment variables

### Configuration

| Component | Detail |
|-----------|--------|
| **Helm Chart** | HashiCorp Vault v0.32.0 |
| **Auth Method** | Kubernetes |
| **Secret Path** | `secret/data/backend-manga2you` |
| **Policy** | `backend-manga2you` — read-only access |
| **Secrets Stored** | AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_DEFAULT_REGION |

### Init Script

On startup, the Vault init ConfigMap automatically:
- Enables Kubernetes auth and configures it with the cluster
- Enables the KV-v2 secret engine
- Writes AWS credentials from Kubernetes secrets to Vault
- Creates a read-only policy for the configured Vault workload

---

## 📊 Monitoring & Observability

### Prometheus Stack

Deployed via ArgoCD (`kube-prometheus-stack` v65.8.1) with optimized resource settings:

| Component | Resources (Request/Limit) | Purpose |
|-----------|---------------------------|---------|
| **Prometheus** | 200m/1 CPU, 512Mi/1Gi RAM | Metrics collection |
| **Node Exporter** | 20m/100m CPU, 30Mi/50Mi RAM | Node-level metrics |
| **Kube State Metrics** | 20m/100m CPU, 50Mi/100Mi RAM | Kubernetes object metrics |
| **Prometheus Operator** | 50m/200m CPU, 50Mi/100Mi RAM | Operator management |

**Configuration Highlights:**
- 7-day data retention with 10GB size limit and 15Gi persistent volume
- 60-second scrape and evaluation interval
- Essential default rules enabled (k8s, apps, nodes, kubeStateMetrics)

### Loki Stack

Log aggregation deployed via ArgoCD (`loki-stack` v2.10.3):

| Component | Configuration |
|-----------|---------------|
| **Loki** | Log retention 168h (7 days), compactor cleanup enabled |
| **Promtail** | DaemonSet collecting logs from all pods |
| **Grafana** | Enabled with Loki as default datasource, 5Gi persistent storage |

### Grafana Dashboards & Alerts

| Dashboard | Description |
|-----------|-------------|
| **4xx Response Codes** | Tracks client error responses (400, 401, 403, 404, etc.) |
| **5xx Response Codes** | Tracks server error responses (500, 502, 503, etc.) |
| **Logs Dashboard** | Real-time log viewer with filtering by namespace, pod, and severity |
| **Metrics Dashboard** | Application and infrastructure metrics overview |

**Alerting:**
- Alerts configured for **4xx response code spikes** — detects client-side issues
- Alerts configured for **5xx response code spikes** — detects server-side failures
- Integrated with the Prometheus alerting pipeline

---

## 🔒 Security Features

### Container Security

| Feature | Implementation | Description |
|---------|----------------|-------------|
| **Non-root user** | Dockerfile | App runs as `read-user` |
| **Read-only group** | Dockerfile | `read-group` for minimal permissions |
| **Root disabled** | `chsh -s /usr/sbin/nologin root` | Prevents root shell access |

### Kubernetes Network Policies

| Resource | Name | Permissions |
|----------|------|-------------|
| **NetworkPolicy** | `backend-ingress` | Allows backend traffic from the `ingress-nginx` and `monitoring` namespaces |
| **NetworkPolicy** | `backend-egress` | Allows DNS and outbound PostgreSQL traffic |

### CI Security Scanning (DevSecOps Pipeline)

| Scanner | Type | Trigger | Threshold |
|---------|------|---------|-----------|
| **Trivy** | Filesystem/Dependency (OCA) | Every build | HIGH, CRITICAL |
| **Snyk** | SAST | Every build | High severity |
| **Semgrep** | SAST (available in agent) | On-demand | — |

### GitOps Security (GitOps Pipeline)

| Scanner | Type | Description |
|---------|------|-------------|
| **gitleaks** | Secret Detection | Scans code and Git commit history for leaked secrets |
| **kube-linter** | Manifest Security | Checks K8s manifests for security and best practice issues |
| **kubeconform** | Schema Validation | Validates YAML against Kubernetes API schemas |

---

## 🚀 Getting Started

### Prerequisites

- AWS CLI configured with appropriate credentials
- Terraform >= 1.0
- kubectl
- Docker & Docker Compose
- Helm 3.x

### 1. Provision AWS Infrastructure

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

### 2. Configure kubectl

```bash
aws eks update-kubeconfig --name <cluster-name> --region us-east-1
```

### 3. Access ArgoCD

```bash
# Get initial admin password
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

# Port-forward to access UI
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

### 4. Deploy All Applications via ArgoCD

```bash
kubectl apply -f argocd/applications/
```

This deploys:
- The production backend application and configured monitoring applications
- Other ArgoCD applications defined in `argocd/applications/`

### 5. Local Jenkins Setup

```bash
cd jenkins
docker network create jenkins
docker build -t myjenkins-blueocean:2.414.2 -f ../dockerfiles/devsecops-container/Dockerfile .
docker-compose up -d
```

### Jenkins Credentials Required

| Credential ID | Type | Purpose |
|---------------|------|---------|
| `DB_HOST` | Secret text | PostgreSQL host |
| `DB_NAME` | Secret text | PostgreSQL database name |
| `DB_USER` | Secret text | PostgreSQL username |
| `DB_PASSWORD` | Secret text | PostgreSQL password |
| `DOCKERHUB_TOKEN` | Secret text | Docker Hub authentication |
| `synk_token` | Secret text | Snyk API authentication |
| `GITHUB_TOKEN` | Secret text | GitHub API token for manifest updates |
| `PRIVATE_SSH_KEY_FOR_THE_REPO` | SSH key | SSH key for cloning private repos |

---

## ⚙️ Configuration

### Application Configuration

The Deployment uses `saberbenhamda0/basic_backend:01` and imports database settings from a Secret named `fast-api-db` in `prod`. Create that Secret separately with `DB_HOST`, `DB_NAME`, `DB_USER`, and `DB_PASSWORD` keys; `DB_PORT` is optional and defaults to `5432`. The example Ingress hostname must be replaced with a hostname you control.

### Scaling Configuration

**Horizontal Pod Autoscaler (HPA):**
- **Minimum replicas:** 1
- **Maximum replicas:** 3
- **Target CPU utilization:** 70%
- **Scale target:** Deployment

---

## 📝 License

This project is developed for academic purposes as part of a DevOps engineering project.

---

## 👥 Contributors

- **Saber Benhamda** — DevOps Engineer

---

<div align="center">

**Built with ❤️ using modern DevSecOps practices**

[![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?style=for-the-badge&logo=kubernetes&logoColor=white)](https://kubernetes.io/)
[![ArgoCD](https://img.shields.io/badge/ArgoCD-EF7B4D?style=for-the-badge&logo=argo&logoColor=white)](https://argoproj.github.io/cd/)
[![Terraform](https://img.shields.io/badge/Terraform-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)](https://www.terraform.io/)
[![AWS](https://img.shields.io/badge/AWS-232F3E?style=for-the-badge&logo=amazon-aws&logoColor=white)](https://aws.amazon.com/)
[![Docker](https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white)](https://www.docker.com/)
[![Jenkins](https://img.shields.io/badge/Jenkins-D24939?style=for-the-badge&logo=jenkins&logoColor=white)](https://www.jenkins.io/)
[![Vault](https://img.shields.io/badge/Vault-FFEC6E?style=for-the-badge&logo=vault&logoColor=black)](https://www.vaultproject.io/)
[![Prometheus](https://img.shields.io/badge/Prometheus-E6522C?style=for-the-badge&logo=prometheus&logoColor=white)](https://prometheus.io/)
[![Grafana](https://img.shields.io/badge/Grafana-F46800?style=for-the-badge&logo=grafana&logoColor=white)](https://grafana.com/)

</div>
