output "eks_admin_policy_arn" {
  value = aws_iam_policy.eks_admin.arn
}

output "cluster_autoscaler_policy_arn" {
  value = aws_iam_policy.cluster_autoscaler.arn
}

output "aws_lbc_policy_arn" {
  value = aws_iam_policy.aws_lbc.arn
}
