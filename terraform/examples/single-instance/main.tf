terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

module "nat" {
  source = "../../modules/instance"

  name                    = var.name
  vpc_id                  = var.vpc_id
  vpc_cidr                = var.vpc_cidr
  public_subnet_id        = var.public_subnet_id
  private_route_table_ids = var.private_route_table_ids
  gateway_version         = var.gateway_version
  instance_type           = var.instance_type
}
