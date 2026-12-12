terraform {
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.30"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.35"
    }
    argocd = {
      source  = "argoproj-labs/argocd"
      version = "7.12.4"
    }
    vault = {
      source = "hashicorp/vault"
    }
  }

  backend "s3" {
    bucket = "backend2you-terraform-state"
    key    = "global/s3/terraform.tfstate"
    region = "us-east-1"

    # Floci
    access_key = "test"
    secret_key = "test"
    endpoints = {
      s3 = "http://localhost:4566"
    }
    use_path_style              = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_requesting_account_id  = true
    skip_region_validation      = true

    use_lockfile = true
    encrypt      = false
  }
}

provider "aws" {
  region     = "us-east-1"
  access_key = "test"
  secret_key = "test"

  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    s3             = "http://localhost:4566"
    ec2            = "http://localhost:4566"
    eks            = "http://localhost:4566"
    rds            = "http://localhost:4566"
    iam            = "http://localhost:4566"
    sts            = "http://localhost:4566"
    kms            = "http://localhost:4566"
    cloudwatch     = "http://localhost:4566"
    cloudwatchlogs = "http://localhost:4566"
    autoscaling    = "http://localhost:4566"
    elbv2          = "http://localhost:4566"
    ssm            = "http://localhost:4566"
    dynamodb       = "http://localhost:4566"
  }
}

provider "helm" {
  kubernetes {
    config_path    = "~/.kube/floci-dev-eks.yaml"
    config_context = "default"
  }
}

provider "kubernetes" {
  host                   = module.eks.aws_eks_cluster.endpoint
  cluster_ca_certificate = base64decode(module.eks.aws_eks_cluster.certificate_authority[0].data)
  token                  = module.eks.token
}

provider "argocd" {
  username = "admin"
  password = "Argocd@2026"
  insecure = true

  port_forward_with_namespace = "argocd"

  kubernetes {
    host                   = module.eks.aws_eks_cluster.endpoint
    cluster_ca_certificate = base64decode(module.eks.aws_eks_cluster.certificate_authority[0].data)
    token                  = module.eks.token
  }
}