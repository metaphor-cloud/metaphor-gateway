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

# A single NAT instance that egresses through a Cloudflare Connector (WARP)
# tunnel. Create the SSM SecureString with the Connector token first, e.g.:
#   aws ssm put-parameter --type SecureString \
#     --name /metaphor-gateway/warp-token --value <token>
# then pass its name as warp_token_ssm_parameter. The module attaches an
# instance profile that can read and decrypt it.
module "nat" {
  source = "../../modules/instance"

  name                     = var.name
  vpc_id                   = var.vpc_id
  vpc_cidr                 = var.vpc_cidr
  public_subnet_id         = var.public_subnet_id
  private_route_table_ids  = var.private_route_table_ids
  warp_token_ssm_parameter = var.warp_token_ssm_parameter
  gateway_version          = var.gateway_version
  instance_type            = var.instance_type
}
