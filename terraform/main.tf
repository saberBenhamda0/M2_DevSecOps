module "vpc" {
  source     = "./modules/vpc"
  cidr_block = "10.0.0.0/16" # 2^16

  public_subnets = {
    public_subnet_k8_a               = { cidr_block = "10.0.1.0/24",  zone = "us-east-1a" }
    public_subnet_k8_b               = { cidr_block = "10.0.2.0/24",  zone = "us-east-1b" }
    public_subnet_vpn                = { cidr_block = "10.0.10.0/24", zone = "us-east-1a" }
    public_subnet_vault              = { cidr_block = "10.0.14.0/24", zone = "us-east-1a" },
    public_subnet_jenkins            = { cidr_block = "10.0.11.0/24", zone = "us-east-1b" }
    public_subnet_postgres_east_1a   = { cidr_block = "10.0.12.0/24", zone = "us-east-1a" }
    public_subnet_postgres_east_1b   = { cidr_block = "10.0.13.0/24", zone = "us-east-1b" }
  }

  private_subnets = {
    private_subnet_k8_a = { cidr_block = "10.0.3.0/24", zone = "us-east-1a" }
    private_subnet_k8_b = { cidr_block = "10.0.4.0/24", zone = "us-east-1b" }
  }
}

module "iam" {
  source = "./modules/iam"
}


module "ssh_keys" {
  source = "./modules/ssh_keys"

  deployer_public_key = var.deployer_public_key
}

module "security_group_keys" {
  source                        = "./modules/security_group"
  vpc_id                        = module.vpc.vpc_id
  k8_public_subnets_cidr_blocks = ["10.0.1.0/24", "10.0.2.0/24"]
  vpn_cicd                      = ["10.0.10.0/24"]
  vault_cidr = ["10.0.14.0/24"]
}

module "postgreSQL" {

  source = "./modules/postgreSQL"

  db_username                       = var.db_username
  db_password                       = var.db_password
  db_name                           = var.db_name
  public_subnet_postgres_east_1a_id = module.vpc.public_subnets["public_subnet_postgres_east_1a"].id
  public_subnet_postgres_east_1b_id = module.vpc.public_subnets["public_subnet_postgres_east_1b"].id

  postgres_sg = module.security_group_keys.postrgesql_security_group_id


}


data "aws_ami" "ubuntu" {
  most_recent = true

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  owners = ["099720109477"] # Canonical
}

module "ec2" {
  source = "./modules/ec2"

  vpc_id                  = module.vpc.vpc_id
  aws_internet_gateway_id = module.vpc.aws_internet_gateway_id

  instances = {

    "jenkins" = {
      ami           = data.aws_ami.ubuntu.id
      instance_type = "t2.micro"
      subnet_id     = module.vpc.public_subnets["public_subnet_jenkins"].id
      private_ip    = "10.0.11.10"
      ssh_key_name  = module.ssh_keys.ssh_developer_key_id
      iam_instance_profile = "ec2-instance-profile"
      security_group_keys = [module.security_group_keys.jenkins_security_group_id]
      # user_data_script = <<-EOF
      #   #!/bin/bash
      #   set -x
      #   exec > >(tee -a /var/log/user-data.log) 2>&1

      #   # ---- SSH key (your existing part) ----
      #   id ubuntu &>/dev/null || useradd -m -s /bin/bash ubuntu
      #   mkdir -p /home/ubuntu/.ssh
      #   echo '${trimspace(var.deployer_public_key)}' >> /home/ubuntu/.ssh/authorized_keys
      #   chown -R ubuntu:ubuntu /home/ubuntu/.ssh
      #   chmod 700 /home/ubuntu/.ssh
      #   chmod 600 /home/ubuntu/.ssh/authorized_keys

      # EOF

      tags = {
        Name = "jenkins-instance"
      }
    },

  }

  depends_on = [module.vpc, module.security_group_keys, module.ssh_keys]
}



module "eks" {
  source = "./modules/eks"

  eks_name = local.eks_name
  eks_version = local.eks_version
  private_subnets =  [ module.vpc.private_subnets["private_subnet_k8_a"].id, module.vpc.private_subnets["private_subnet_k8_b"].id ]
  public_subnets = [ module.vpc.public_subnets["public_subnet_k8_a"].id, module.vpc.public_subnets["public_subnet_k8_b"].id]
  cluster_autoscaler_arn = module.iam.cluster_autoscaler_arn

  depends_on = [ module.vpc ]

}

resource "aws_eks_access_entry" "manager" {
  cluster_name      = local.eks_name
  principal_arn     = module.iam.eks_admin_role_arn
  kubernetes_groups = ["my-admin"]

  depends_on = [module.eks]
}

resource "aws_eks_access_entry" "developer" {
  cluster_name      = local.eks_name
  principal_arn     = module.iam.developer_user_arn
  kubernetes_groups = ["developers"]

  depends_on = [module.eks]
}


# metrics servier for pod auto scaling
# resource "helm_release" "metrics_server" {
#   name = "metrics-server"

#   repository = "https://kubernetes-sigs.github.io/metrics-server/"
#   chart      = "metrics-server"
#   namespace  = "kube-system"
#   version    = "3.12.1"

#   values = [file("${path.module}/values/metrics-server.yaml")]

#   depends_on = [module.eks.aws_eks_node_group]
# }

resource "argocd_repository" "manifest_repo" {
  repo = "https://github.com/saberBenhamda0/monolithic-devops-project.git"
  # For private repos, add username/password or ssh_private_key here

  depends_on = [
    helm_release.argocd
  ]
}


# argocd installation
resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  namespace        = "argocd"
  create_namespace = true
  replace          = true
  cleanup_on_fail  = true
  atomic           = true
  timeout          = 600
  version          = "9.2.2"

  skip_crds = true

  set_sensitive {
    name  = "configs.secret.argocdServerAdminPassword"
    value = "$2a$10$0HG/IxPt9.uvDNi9YwF40OtYjVZ4WUXj0spmykRD38d/12DZQIDRi"
  }

  set {
    name  = "configs.secret.argocdServerAdminPasswordMtime"
    value = "2026-12-11T19:55:00Z"
  }
}


# argocd application for manga2you
# resource "argocd_application" "prod-manga2you" {
#   metadata {
#     name      = "prod-manga2you"
#     namespace = "argocd"
#   }

#   spec {
#     project = "default"
#     source {
#       repo_url        = argocd_repository.manifest_repo.repo
#       target_revision = "main"
#       path            = "infrastructure" # Path to your production manifest
#     }
#     destination {
#       server    = "https://kubernetes.default.svc"
#       namespace = "prod"
#     }
#     sync_policy {
#       automated {
#         prune     = true
#         self_heal = true
#       }
#     }
#   }
# }

# resource "helm_release" "cluster_autoscaler" {
#   name = "autoscaler"

#   repository = "https://kubernetes.github.io/autoscaler"
#   chart      = "cluster-autoscaler"
#   namespace  = "kube-system"
#   version    = "9.37.0"

#   set {
#     name  = "rbac.serviceAccount.name"
#     value = "cluster-autoscaler"
#   }

#   set {
#     name  = "autoDiscovery.clusterName"
#     value = module.eks.aws_eks_cluster.name
#   }

#   # MUST be updated to match your region 
#   set {
#     name  = "awsRegion"
#     value = "us-east-1"
#   }

#   depends_on = [helm_release.metrics_server]
# }

# resource "helm_release" "aws_lbc" {
#   name = "aws-load-balancer-controller"

#   repository = "https://aws.github.io/eks-charts"
#   chart      = "aws-load-balancer-controller"
#   namespace  = "kube-system"
#   version    = "1.7.2"

#   set {
#     name  = "clusterName"
#     value = module.eks.aws_eks_cluster.name
#   }

#   set {
#     name  = "serviceAccount.name"
#     value = "aws-load-balancer-controller"
#   }
#   set {
#     name  = "vpcId"
#     value = module.vpc.vpc_id
#   }

#   depends_on = [helm_release.cluster_autoscaler]
# }



