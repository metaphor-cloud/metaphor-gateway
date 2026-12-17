variable "region" {
  description = "Region to deploy in. null uses the AWS CLI's configured region."
  type        = string
  default     = null
}

variable "name" {
  description = "Name for the stack and the VPC."
  type        = string
  default     = "metaphor-nat"
}

variable "vpc_cidr" {
  description = "CIDR of the VPC this example creates."
  type        = string
  default     = "10.0.0.0/16"
}

variable "instance_type" {
  description = "Graviton instance type for the gateway."
  type        = string
  default     = "t4g.small"
}

variable "gateway_version" {
  description = "latest, stable, or a published version."
  type        = string
  default     = "latest"
}

variable "warp_token_parameter_prefix" {
  description = "SSM prefix holding a Cloudflare connector token for this Availability Zone. Empty runs without Cloudflare."
  type        = string
  default     = ""
}

variable "create_test_workload" {
  description = "Launch a t4g.nano in the private subnet, reachable through Systems Manager, to see egress work."
  type        = bool
  default     = false
}
