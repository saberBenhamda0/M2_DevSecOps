module "role" {
  source = "./role"
}

module "policy" {
  source = "./policy"
}

module "user" {
  source = "./user"
}

module "attachment" {
  source = "./attachment"

  eks_admin_role_name  = module.role.eks_admin_role_name
  eks_admin_policy_arn = module.policy.eks_admin_policy_arn

  cluster_autoscaler_role_name  = module.role.cluster_autoscaler_role_name
  cluster_autoscaler_policy_arn = module.policy.cluster_autoscaler_policy_arn

  aws_lbc_role_name  = module.role.aws_lbc_role_name
  aws_lbc_policy_arn = module.policy.aws_lbc_policy_arn

  jenkins_deploy_role_name = module.role.jenkins_deploy_role_name
}
