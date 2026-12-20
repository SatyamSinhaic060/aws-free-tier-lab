output "ecr_public_repository_uri" {
  description = "URI of the ECR Public repository in us-east-1."
  value       = aws_ecrpublic_repository.lab.repository_uri
}

output "cloudfront_domain_name" {
  description = "Default *.cloudfront.net domain name of the edge distribution."
  value       = aws_cloudfront_distribution.edge.domain_name
}

output "cloudfront_distribution_arn" {
  description = "ARN of the CloudFront distribution."
  value       = aws_cloudfront_distribution.edge.arn
}

output "edge_origin_bucket_name" {
  description = "Name of the private S3 static origin bucket."
  value       = aws_s3_bucket.edge_origin.bucket
}

output "codebuild_project_name" {
  description = "Name of the starter CodeBuild project."
  value       = aws_codebuild_project.sec_check.name
}

output "codepipeline_arn" {
  description = "ARN of the optional CodePipeline V1 skeleton (null when disabled)."
  value       = try(aws_codepipeline.lab[0].arn, null)
}

output "glue_catalog_database_name" {
  description = "Name of the metadata-only Glue Data Catalog database."
  value       = aws_glue_catalog_database.security_logs.name
}

output "amplify_app_id" {
  description = "ID of the optional Amplify app shell (null when disabled)."
  value       = try(aws_amplify_app.lab[0].id, null)
}

output "swf_domain_arn" {
  description = "ARN of the optional legacy SWF domain (null when disabled)."
  value       = try(aws_swf_domain.lab[0].arn, null)
}

output "prometheus_workspace_arn" {
  description = "ARN of the optional Managed Prometheus workspace (null when disabled)."
  value       = try(aws_prometheus_workspace.lab[0].arn, null)
}
