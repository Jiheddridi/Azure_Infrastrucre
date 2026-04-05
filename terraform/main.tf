# Déclare quel provider Terraform utiliser (Azure = azurerm)
terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
      # ~> 3.0 = accepte 3.x mais pas 4.x (contrainte de version souple)
    }
  }
}

# Configure le provider Azure
provider "azurerm" {
  features {}
  # features {} est obligatoire même vide (requis par le provider azurerm)
}

# Référence le Resource Group existant (déjà créé avec az CLI)
data "azurerm_resource_group" "rg" {
  name = var.resource_group_name
  # "data" = lire une ressource existante (vs "resource" = créer)
}

# Référence l'ACR existant
data "azurerm_container_registry" "acr" {
  name                = var.acr_name
  resource_group_name = data.azurerm_resource_group.rg.name
}

# Créer le cluster AKS
resource "azurerm_kubernetes_cluster" "aks" {
  name                = var.aks_name
  resource_group_name = data.azurerm_resource_group.rg.name
  location            = data.azurerm_resource_group.rg.location
  dns_prefix          = "aksmaster"
  # dns_prefix : préfixe de l'URL de l'API server Kubernetes (aksmaster.hcp.francecentral.azmk8s.io)

  default_node_pool {
    name       = "default"
    node_count = 1
    # 1 nœud suffisant pour les labs (économie de crédit)
    vm_size    = "Standard_B2s"
    # B2s : 2 vCPU, 4 GB RAM — minimum recommandé pour AKS
  }

  identity {
    type = "SystemAssigned"
    # SystemAssigned = Azure crée automatiquement une Managed Identity pour le cluster
    # Cette identité sera utilisée pour accéder à ACR, au VNet, etc.
    # Pas besoin de gérer de secrets ou credentials manuellement
  }

  network_profile {
    network_plugin = "azure"
    # azure = CNI plugin. Les pods ont des IPs du VNet (vs kubenet où les pods ont des IPs privées)
    load_balancer_sku = "standard"
    # standard = requis pour les fonctionnalités avancées (availability zones, etc.)
  }
}

# Donner à AKS le droit de puller des images depuis ACR
resource "azurerm_role_assignment" "aks_acr_pull" {
  scope                = data.azurerm_container_registry.acr.id
  # scope : sur quelle ressource s'applique ce rôle (l'ACR)
  role_definition_name = "AcrPull"
  # AcrPull : rôle built-in qui permet uniquement de puller des images (pas pusher, pas admin)
  principal_id         = azurerm_kubernetes_cluster.aks.kubelet_identity[0].object_id
  # kubelet_identity : l'identité des nœuds du cluster (les VMs qui font tourner les pods)
  # [0] : première identité (il n'y en a généralement qu'une)
}
