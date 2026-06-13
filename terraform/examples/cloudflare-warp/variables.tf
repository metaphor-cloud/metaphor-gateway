variable "region" {
  description = "AWS region to deploy into."
  type        = string
}

variable "name" {
  description = "Name prefix for all resources."
  type        = string
  default     = "metaphor-nat-cf"
}

variable "vpc_id" {
  description = "VPC where the NAT instance is deployed."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC."
  type        = string
}

variable "public_subnet_id" {
  description = "Public subnet for the NAT instance (still needed to reach SSM and Cloudflare's edge)."
  type        = string
}

variable "private_route_table_ids" {
  description = "Private route tables that should default-route through the NAT instance."
  type        = list(string)
}

variable "warp_token_ssm_parameter" {
  description = "Name of the SSM SecureString parameter holding the Cloudflare Connector token (with leading slash, e.g. /metaphor-gateway/warp-token)."
  type        = string
}

variable "gateway_version" {
  description = "Metaphor Gateway version ('latest' or a published version)."
  type        = string
  default     = "latest"
}

variable "instance_type" {
  description = "ARM64/Graviton instance type."
  type        = string
  default     = "t4g.small"
}
