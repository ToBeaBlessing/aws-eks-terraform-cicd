terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  backend "s3" {
    bucket       = "tfstate-665168932835-p2"
    key          = "p2/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}
provider "aws" {
  region = "us-east-1"
}
locals {
  name = "p2-web"
}
module "vpc" {
  source = "./modules/vpc"
  name   = local.name
}
module "iam" {
  source     = "./modules/iam"
  name       = local.name
  github_sub = "repo:ToBeaBlessing@180509701/aws-eks-terraform-cicd@1484803432:ref:refs/heads/main"
}
module "eks" {
  source           = "./modules/eks"
  name             = local.name
  subnet_ids       = module.vpc.private_subnet_ids
  cluster_role_arn = module.iam.cluster_role_arn
  node_role_arn    = module.iam.node_role_arn
  deploy_role_arn  = module.iam.deploy_role_arn
}
resource "aws_ecr_repository" "web" {
  name         = local.name
  force_delete = true
}
output "deploy_role_arn" {
  value = module.iam.deploy_role_arn
}