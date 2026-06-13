variable "name" {
  description = "Name prefix for all resources created by this module."
  type        = string
}

variable "vpc_id" {
  description = "VPC where the NAT instance is deployed."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC. Scopes the security group so only VPC traffic can be forwarded."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block, e.g. 10.0.0.0/16."
  }
}

variable "public_subnet_id" {
  description = "Public subnet (with an internet gateway route) where the NAT instance is launched."
  type        = string
}

variable "private_route_table_ids" {
  description = "Route table IDs of private subnets. Each gets a 0.0.0.0/0 route through the NAT instance."
  type        = list(string)
}

variable "gateway_version" {
  description = "Metaphor Gateway version. Use 'latest' for the newest published AMI or pin a published version (e.g. 1.4.0)."
  type        = string
  default     = "latest"

  validation {
    condition     = can(regex("^(latest|[0-9A-Za-z][0-9A-Za-z._-]*)$", var.gateway_version))
    error_message = "gateway_version must be 'latest' or a published version label."
  }
}

variable "instance_type" {
  description = "EC2 instance type (ARM64/Graviton). t4g.small handles most workloads."
  type        = string
  default     = "t4g.small"

  validation {
    condition = contains([
      "t4g.nano", "t4g.micro", "t4g.small", "t4g.medium", "t4g.large",
      "c6g.medium", "c6g.large", "c6g.xlarge",
      "c7g.medium", "c7g.large", "c7g.xlarge",
    ], var.instance_type)
    error_message = "instance_type must be one of the supported ARM64/Graviton types."
  }
}

variable "create_eip" {
  description = "Allocate and associate a new Elastic IP. Ignored when eip_allocation_id is set. Set false to rely on the subnet's auto-assigned public IP."
  type        = bool
  default     = true
}

variable "eip_allocation_id" {
  description = "Existing Elastic IP allocation ID (eipalloc-...) to associate instead of creating a new one."
  type        = string
  default     = null
}

variable "warp_token_ssm_parameter" {
  description = "Name of an SSM SecureString parameter (with leading slash, e.g. /metaphor-gateway/warp-token) holding a Cloudflare Connector token. When set, the module attaches an instance profile that can read it and the gateway egresses through the Cloudflare (WARP) tunnel. Leave null for direct internet egress."
  type        = string
  default     = null
}
