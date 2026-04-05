output "aks_cluster_name" {
  value       = azurerm_kubernetes_cluster.aks.name
  description = "Nom du cluster AKS créé"
}

output "kube_config" {
  value     = azurerm_kubernetes_cluster.aks.kube_config_raw
  # kube_config_raw : fichier kubeconfig complet pour se connecter au cluster
  sensitive = true
  # sensitive = true : Terraform ne l'affiche pas en clair dans le terminal
}
