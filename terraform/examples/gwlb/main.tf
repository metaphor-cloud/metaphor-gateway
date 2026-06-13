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

module "gateway" {
  source = "../../modules/gwlb"

  name     = var.name
  vpc_id   = var.vpc_id
  vpc_cidr = var.vpc_cidr

  # All three lists are paired by index: entry N of each belongs to the
  # same availability zone.
  endpoint_subnet_ids     = var.endpoint_subnet_ids
  private_route_table_ids = var.private_route_table_ids
  public_subnet_ids       = var.public_subnet_ids

  eips_per_az        = var.eips_per_az
  eip_allocation_ids = var.eip_allocation_ids

  gateway_version  = var.gateway_version
  instance_type    = var.instance_type
  min_size         = var.min_size
  max_size         = var.max_size
  desired_capacity = var.desired_capacity
}
