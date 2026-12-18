variable "name" {
  description = "CloudFormation stack name. Also prefixes the gateway's resources."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{0,27}$", var.name))
    error_message = "name must start with a letter and hold at most 28 letters, digits and hyphens."
  }
}

variable "vpc_id" {
  description = "VPC to deploy the gateways into."
  type        = string
}

variable "public_subnet_ids" {
  description = "One public subnet (default route to an internet gateway) per Availability Zone. Gateways egress from here."
  type        = list(string)
}

variable "endpoint_subnet_ids" {
  description = "One to six subnets, one per Availability Zone, that each get a Gateway Load Balancer endpoint. Paired by position with private_route_table_ids."
  type        = list(string)

  validation {
    condition     = length(var.endpoint_subnet_ids) >= 1 && length(var.endpoint_subnet_ids) <= 6
    error_message = "Give between one and six endpoint subnets."
  }
}

variable "private_route_table_ids" {
  description = "One route table per endpoint subnet, in the same order. The stack adds a 0.0.0.0/0 route to that zone's endpoint in each, so they must not already have one."
  type        = list(string)

  validation {
    condition     = length(var.private_route_table_ids) >= 1 && length(var.private_route_table_ids) <= 6
    error_message = "Give between one and six route tables."
  }
}

variable "appliance_subnet_ids" {
  description = "Dedicated subnets, one per Availability Zone, for the load balancer and the gateways. Empty puts them in the endpoint subnets."
  type        = list(string)
  default     = []
}

variable "eips_per_az" {
  description = "Elastic IPs per Availability Zone. 1 is one stable address per zone; 2 or more is a fixed pool that never uses a transient address during updates; 0 uses auto-assigned public addresses that change on every replacement."
  type        = number
  default     = 1
}

variable "eip_allocation_ids" {
  description = "Existing Elastic IP allocations: eips_per_az of them for each public subnet, in subnet order. Empty allocates new ones."
  type        = list(string)
  default     = []
}

variable "desired_capacity" {
  description = "Gateways to run. At least one per Availability Zone."
  type        = number
  default     = 2
}

variable "min_size" {
  description = "Smallest number of gateways the Auto Scaling group keeps."
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Largest number of gateways the Auto Scaling group runs."
  type        = number
  default     = 3
}

variable "gateway_version" {
  description = "latest, stable, or a published version such as 1.0.19."
  type        = string
  default     = "latest"
}

variable "instance_type" {
  description = "Graviton instance type for each gateway."
  type        = string
  default     = "t4g.small"
}

variable "enable_cloudwatch" {
  description = "Publish gateway metrics and logs to CloudWatch."
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "Days to keep the gateway's CloudWatch logs."
  type        = number
  default     = 7
}

variable "warp_token_parameter_prefix" {
  description = "SSM parameter prefix holding one Cloudflare connector token per Availability Zone, read as <prefix>/<az-name>. Empty disables the Cloudflare connector."
  type        = string
  default     = ""
}

variable "warp_client_cidrs" {
  description = "CIDRs that Cloudflare WARP clients source from. Only used with a connector token prefix."
  type        = list(string)
  default     = ["100.96.0.0/12"]
}

variable "ship_connection_receipts" {
  description = "Which connection receipts the gateways copy to the dashboard: Off, Failures or All."
  type        = string
  default     = "Off"
}

variable "siem_hec_token_parameter" {
  description = "Name of an SSM SecureString holding an HTTP Event Collector token. Empty disables HEC shipping."
  type        = string
  default     = ""
}

variable "siem_hec_url" {
  description = "Splunk-compatible HEC endpoint. Only used with a HEC token parameter."
  type        = string
  default     = "https://hec.huntress.io/services/collector"
}

variable "siem_syslog_target" {
  description = "Syslog collector, for example udp://10.0.1.20:514. Empty disables syslog shipping."
  type        = string
  default     = ""
}

variable "siem_sources" {
  description = "Records the SIEM sinks receive: any of connections, events, journal."
  type        = list(string)
  default     = ["connections", "events", "journal"]
}

variable "huntress_account_key_parameter" {
  description = "Name of an SSM SecureString holding a Huntress account key. Empty skips the Huntress agent."
  type        = string
  default     = ""
}

variable "huntress_organization_key" {
  description = "Huntress organization the gateways' agents join. Required with the account key parameter."
  type        = string
  default     = ""
}

variable "huntress_agent_tags" {
  description = "Tags for the Huntress agents."
  type        = list(string)
  default     = []
}

variable "max_connections_per_source" {
  description = "Most connections one source address may hold at once. null keeps the gateway's default (4096); 0 removes the limit."
  type        = number
  default     = null
}

variable "max_connections" {
  description = "Size of the connection table. null sizes it from instance memory."
  type        = number
  default     = null
}

variable "enable_ssm_agent" {
  description = "Run the Systems Manager agent on the gateways, which allows a root shell through Session Manager. Off by default."
  type        = bool
  default     = false
}

variable "auto_update_enabled" {
  description = "With gateway_version latest or stable, replace the gateways by instance refresh when a newer AMI is published on that channel."
  type        = bool
  default     = true
}

variable "update_check_schedule" {
  description = "EventBridge schedule for the update check, for example rate(1 day)."
  type        = string
  default     = "rate(1 day)"
}

variable "update_notification_email" {
  description = "Address notified when an instance refresh starts for a new AMI. Empty skips it."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Tags for the stack and every resource in it."
  type        = map(string)
  default     = {}
}
