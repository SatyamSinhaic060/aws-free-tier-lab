output "cluster_name" {
  description = "Name of the EKS cluster."
  value       = try(module.eks.cluster_name, null)
}

output "cluster_arn" {
  description = "ARN of the EKS cluster."
  value       = try(module.eks.cluster_arn, null)
}

output "cluster_endpoint" {
  description = "Kubernetes API server endpoint URL."
  value       = try(module.eks.cluster_endpoint, null)
}

output "cluster_version" {
  description = "Kubernetes version running on the control plane."
  value       = try(module.eks.cluster_version, null)
}

output "cluster_security_group_id" {
  description = "ID of the EKS cluster security group."
  value       = try(module.eks.cluster_security_group_id, null)
}

output "update_kubeconfig_command" {
  description = "Copy-paste command to configure kubectl for this EKS cluster."
  value       = "aws eks update-kubeconfig --region ${data.aws_region.current.region} --name ${module.eks.cluster_name}"
}
