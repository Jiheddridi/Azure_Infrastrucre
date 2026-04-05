<div align="center">

<img src="https://img.shields.io/badge/Azure-0078D4?style=for-the-badge&logo=microsoftazure&logoColor=white"/>
<img src="https://img.shields.io/badge/Terraform-7B42BC?style=for-the-badge&logo=terraform&logoColor=white"/>
<img src="https://img.shields.io/badge/Kubernetes-326CE5?style=for-the-badge&logo=kubernetes&logoColor=white"/>
<img src="https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white"/>
<img src="https://img.shields.io/badge/Flask-000000?style=for-the-badge&logo=flask&logoColor=white"/>
<img src="https://img.shields.io/badge/Bicep-0078D4?style=for-the-badge&logo=microsoftazure&logoColor=white"/>

# ☁️ AzureMaster Lab

**Projet fil rouge de préparation à la certification AZ-104**  
Infrastructure cloud complète déployée sur Azure Student — du réseau à l'application Flask en production.

[Architecture](#-architecture) · [Phases](#-phases) · [Démarrage rapide](#-démarrage-rapide) · [Stack](#-stack-technique)

</div>

---

## 🗺 Architecture

```
                         INTERNET
                             │
                    ┌────────▼────────┐
                    │   App Service   │  webapp-azuremaster2026.azurewebsites.net
                    │  slot: staging  │  slot: production
                    └────────┬────────┘
                             │  swap (zero-downtime)
                    ┌────────▼────────┐
                    │   AKS Cluster   │  aks-master (1 nœud Standard_B2s)
                    │  flask-app:latest│  HPA: 1→4 pods @ CPU 70%
                    └────────┬────────┘
                             │  AcrPull (Managed Identity)
                    ┌────────▼────────┐
                    │      ACR        │  acrmaster2026.azurecr.io
                    │  flask-app:latest│  Built via az acr build
                    └─────────────────┘

  ┌──────────────────────────────────────────────────────────────┐
  │              VNet  vnet-main  (10.0.0.0/16)                  │
  │                                                              │
  │   ┌──────────────────────┐   ┌──────────────────────┐        │
  │   │  subnet-app          │   │  subnet-db           │        │
  │   │  10.0.1.0/24         │   │  10.0.2.0/24         │        │
  │   │  vm-web (B1s)        │   │  (réservé DB)        │        │
  │   │  NSG: 80,443,22      │   │                      │        │
  │   └──────────────────────┘   └──────────────────────┘        │
  └──────────────────┬───────────────────────────────────────────┘
                     │  VNet Peering (Bicep)
  ┌──────────────────▼───────────────────────────────────────────┐
  │              vnet-secondary  (10.1.0.0/16)                   │
  └──────────────────────────────────────────────────────────────┘

  Storage Account ── Key Vault ── RBAC / Managed Identity
```

---

## 📋 Phases

### ✅ Phase 1 — Networking
> **Outils : Azure CLI + Bicep**

| Ressource | Détail |
|-----------|--------|
| Resource Group | `rg-azuremaster` — `francecentral` |
| VNet principal | `vnet-main` — `10.0.0.0/16` |
| Subnets | `subnet-app (10.0.1.0/24)` · `subnet-db (10.0.2.0/24)` |
| NSG | Règles HTTP/HTTPS/SSH (IP restreinte) |
| VNet Peering | Bidirectionnel vers `vnet-secondary` — déployé en **Bicep** |

```bash
az deployment group create \
  --resource-group rg-azuremaster \
  --template-file phase1-network/peering.bicep
```

---

### ✅ Phase 2 — Compute
> **Outils : Azure CLI + ARM Template**

| Ressource | Détail |
|-----------|--------|
| VM | `vm-web` — Ubuntu 22.04 — Standard_B1s |
| IP publique | Statique — connexion SSH directe |
| Load Balancer | SKU Basic — déployé via **ARM Template** |
| App Service | `webapp-azuremaster2026` — Plan F1/B1 |
| Deployment Slot | `staging` → swap vers `production` (zero-downtime) |

```bash
az deployment group create \
  --resource-group rg-azuremaster \
  --template-file phase2-compute/lb.json \
  --mode Incremental

az webapp deployment slot swap \
  --name webapp-azuremaster2026 \
  --resource-group rg-azuremaster \
  --slot staging --target-slot production
```

---

### ✅ Phase 3 — Containers
> **Outils : Terraform + Kubernetes + Docker + ACR + Flask**

#### Ressources déployées

| Ressource | Nom | Détail |
|-----------|-----|--------|
| ACR | `acrmaster2026` | SKU Basic — `francecentral` |
| Image | `flask-app:latest` | `acrmaster2026.azurecr.io/flask-app:latest` |
| AKS | `aks-master` | 1 nœud Standard_B2s — Terraform |
| Role Assignment | `AcrPull` | Managed Identity AKS → ACR |

#### Kubernetes — ce qui tourne sur le cluster

**1️⃣ Deployment**
| Paramètre | Valeur |
|-----------|--------|
| Nom | `flask-app` |
| Image | `acrmaster2026.azurecr.io/flask-app:latest` |
| Replicas | 2 |
| Pods | `flask-app-f96bd68dc-tdhtp` · `flask-app-f96bd68dc-xmtdr` |
| Stratégie | RollingUpdate — zero-downtime |

**2️⃣ Service**
| Paramètre | Valeur |
|-----------|--------|
| Nom | `flask-app-service` |
| Type | `LoadBalancer` → IP publique Azure |
| Port client | `80` |
| Port container | `8000` (Gunicorn/Flask) |

**3️⃣ HPA**
| Paramètre | Valeur |
|-----------|--------|
| Nom | `flask-app-hpa` |
| Déploiement ciblé | `flask-app` |
| Min replicas | 1 |
| Max replicas | 4 |
| Seuil CPU | 70% |

```bash
# Build et push l'image Flask
az acr build --registry acrmaster2026 --image flask-app:latest phase3-containers/

# Déployer AKS via Terraform
cd phase3-containers/terraform
terraform init && terraform apply

# Connecter kubectl
az aks get-credentials --resource-group rg-azuremaster --name aks-master

# Déployer sur Kubernetes
kubectl apply -f phase3-containers/k8s/

# Vérifier les pods
kubectl get pods
# flask-app-f96bd68dc-tdhtp   Running
# flask-app-f96bd68dc-xmtdr   Running

# Récupérer l'IP publique du service
kubectl get service flask-app-service
```

---

### ✅ Phase 4 — Storage & Identity
> **Outils : Azure CLI**

| Ressource | Détail |
|-----------|--------|
| Storage Account | `stmaster2026` — LRS — StorageV2 — Hot — TLS 1.2 |
| Blob Container | Privé — accès via SAS token ou Managed Identity |
| SAS Token | Scope limité (Blob, R/W/D/L, expiry 24h) |
| RBAC | `Storage Blob Data Contributor` — scope ressource |
| Managed Identity | `id-myapp` — rôle `Storage Blob Data Reader` |
| Key Vault | `kv-master2026` — mode RBAC — secrets chiffrés HSM |

```bash
az keyvault secret set \
  --vault-name kv-master2026 \
  --name db-password \
  --value "***"
```

---

### 🔜 À venir

- [ ] **Phase 5** — Azure Monitor · Log Analytics · Alertes CPU · Backup VM · Network Watcher
- [ ] **Phase 4 suite** — Resource Locks · Azure Policy (tag enforcement)
- [ ] **Phase 6** — SSL managé gratuit · Custom domain

---

## 🚀 Démarrage rapide

### Prérequis

```bash
# Azure CLI
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash && az login

# Terraform
sudo apt install terraform

# kubectl
az aks install-cli
```

### Déploiement complet

```bash
git clone https://github.com/Jiheddridi/azuremaster-lab.git
cd azuremaster-lab

# Phase 1 — Réseau
chmod +x phase1-network/deploy.sh && ./phase1-network/deploy.sh

# Phase 2 — Compute
chmod +x phase2-compute/deploy.sh && ./phase2-compute/deploy.sh

# Phase 3 — Containers
az acr create --resource-group rg-azuremaster --name acrmaster2026 --sku Basic
az acr build --registry acrmaster2026 --image flask-app:latest phase3-containers/
cd phase3-containers/terraform && terraform init && terraform apply
az aks get-credentials --resource-group rg-azuremaster --name aks-master
kubectl apply -f ../k8s/
kubectl get service flask-app-service
```

### Gestion du crédit Azure Student 💰

```bash
./scripts/stop-session.sh   # fin de session — éteint VM + supprime AKS
./scripts/start-session.sh  # début de session — redémarre tout
```

| Ressource | Action | Économie |
|-----------|--------|---------|
| AKS | Supprimer après session | ~$1/heure |
| VM | `deallocate` (pas `stop`) | ~$0.01/heure |
| App Service | Repasser en F1 | ~$0.02/heure |
| ACR Basic | Laisser actif | ~$5/mois fixe |

---

## 🛠 Stack technique

| Couche | Outil | Usage |
|--------|-------|-------|
| Infra as Code | **Terraform** | AKS, Role Assignment ACR→AKS |
| Infra as Code | **Bicep** | VNet Peering, NSG |
| Infra as Code | **ARM Template** | Load Balancer |
| Application | **Flask + Gunicorn** | App Python — port 8000 |
| Container Runtime | **Docker** | Image `flask-app:latest` |
| Container Registry | **Azure ACR** | Registry privé `acrmaster2026` |
| Orchestration | **Kubernetes (AKS)** | Deployment, Service LB, HPA, Secrets |
| Compute | **Azure VM B1s** | Ubuntu 22.04 |
| Réseau | **Azure VNet + NSG** | Isolation réseau multi-subnet |
| Identité | **Managed Identity + RBAC** | Accès sans credentials hardcodés |
| Secrets | **Azure Key Vault** | Credentials chiffrés HSM |
| Stockage | **Azure Storage Account** | Blob, SAS tokens |
| Déploiement app | **App Service + Slots** | Zero-downtime swap |

---

## 📂 Structure du projet

```
azuremaster-lab/
├── 📁 scripts/
│   ├── start-session.sh
│   └── stop-session.sh
├── 📁 phase1-network/
│   ├── deploy.sh
│   ├── peering.bicep
│   └── nsg.bicep
├── 📁 phase2-compute/
│   ├── deploy.sh
│   └── lb.json
├── 📁 phase3-containers/
│   ├── Dockerfile
│   ├── 📁 src/                  ← code Flask
│   ├── 📁 terraform/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── 📁 k8s/
│       ├── deployment.yaml      ← flask-app, 2 replicas
│       ├── service.yaml         ← flask-app-service, LB port 80→8000
│       ├── hpa.yaml             ← flask-app-hpa, CPU 70%
│       └── secret.yaml.template
└── 📁 phase4-storage/
    └── deploy.sh
```

---

## 🎯 Domaines AZ-104 couverts

```
Domaine AZ-104                           Couvert par ce projet
──────────────────────────────────────   ──────────────────────────────────
Manage identities & governance           RBAC, Managed Identity, Key Vault
Implement and manage storage             Storage Account, Blob, SAS tokens
Deploy and manage compute resources      VM, AKS, App Service, Slots
Implement virtual networking             VNet, Subnet, NSG, Peering, LB
Monitor and maintain Azure resources     Phase 5 — en cours
```

---

<div align="center">

Compte Azure Student · $100 crédit · francecentral  
Projet réalisé dans le cadre de la préparation **AZ-104 — Microsoft Azure Administrator**

</div>
