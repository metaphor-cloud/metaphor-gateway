# The gateway fleet is the released CloudFormation template, deployed as a
# stack. The template carries custom resources and Lambda functions that a
# Terraform copy could not keep identical, so this module passes parameters and
# nothing else.

locals {
  template_path    = "${path.module}/../../../cloudformation/gwlb-metaphor-gateway.yml"
  endpoint_subnets = concat(var.endpoint_subnet_ids, ["", "", "", "", "", ""])
  route_tables     = concat(var.private_route_table_ids, ["", "", "", "", "", ""])
}

# CloudFormation takes a template over 51,200 bytes only from S3.
resource "aws_s3_bucket" "template" {
  bucket_prefix = "${lower(var.name)}-tpl-"
  force_destroy = true
  tags          = var.tags
}

resource "aws_s3_bucket_public_access_block" "template" {
  bucket                  = aws_s3_bucket.template.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "template" {
  bucket = aws_s3_bucket.template.id
  key    = "gwlb-metaphor-gateway-${filemd5(local.template_path)}.yml"
  source = local.template_path
}

resource "aws_cloudformation_stack" "gateway" {
  name         = var.name
  template_url = "https://${aws_s3_bucket.template.bucket_regional_domain_name}/${aws_s3_object.template.key}"
  capabilities = ["CAPABILITY_IAM"]
  tags         = var.tags

  parameters = {
    VpcId                       = var.vpc_id
    ApplianceSubnets            = join(",", var.appliance_subnet_ids)
    PublicSubnets               = join(",", var.public_subnet_ids)
    EipAllocationIds            = join(",", var.eip_allocation_ids)
    EipsPerAz                   = tostring(var.eips_per_az)
    EndpointSubnet1             = local.endpoint_subnets[0]
    EndpointSubnet2             = local.endpoint_subnets[1]
    EndpointSubnet3             = local.endpoint_subnets[2]
    EndpointSubnet4             = local.endpoint_subnets[3]
    EndpointSubnet5             = local.endpoint_subnets[4]
    EndpointSubnet6             = local.endpoint_subnets[5]
    PrivateRouteTable1          = local.route_tables[0]
    PrivateRouteTable2          = local.route_tables[1]
    PrivateRouteTable3          = local.route_tables[2]
    PrivateRouteTable4          = local.route_tables[3]
    PrivateRouteTable5          = local.route_tables[4]
    PrivateRouteTable6          = local.route_tables[5]
    GatewayVersion              = var.gateway_version
    InstanceType                = var.instance_type
    DesiredCapacity             = tostring(var.desired_capacity)
    MinSize                     = tostring(var.min_size)
    MaxSize                     = tostring(var.max_size)
    EnableCloudWatch            = tostring(var.enable_cloudwatch)
    LogRetentionDays            = tostring(var.log_retention_days)
    WarpTokenParameterPrefix    = var.warp_token_parameter_prefix
    WarpClientCidrs             = join(",", var.warp_client_cidrs)
    ShipConnectionReceipts      = var.ship_connection_receipts
    SiemHecTokenParameter       = var.siem_hec_token_parameter
    SiemHecUrl                  = var.siem_hec_url
    SiemSyslogTarget            = var.siem_syslog_target
    SiemSources                 = join(",", var.siem_sources)
    HuntressAccountKeyParameter = var.huntress_account_key_parameter
    HuntressOrganizationKey     = var.huntress_organization_key
    HuntressAgentTags           = join(",", var.huntress_agent_tags)
    MaxConnectionsPerSource     = var.max_connections_per_source == null ? "" : tostring(var.max_connections_per_source)
    MaxConnections              = var.max_connections == null ? "" : tostring(var.max_connections)
    EnableSsmAgent              = tostring(var.enable_ssm_agent)
    AutoUpdateEnabled           = tostring(var.auto_update_enabled)
    UpdateCheckSchedule         = var.update_check_schedule
    UpdateNotificationEmail     = var.update_notification_email
  }

  lifecycle {
    precondition {
      condition     = length(var.endpoint_subnet_ids) == length(var.private_route_table_ids)
      error_message = "endpoint_subnet_ids and private_route_table_ids pair by position and must be the same length."
    }
    precondition {
      condition     = length(var.eip_allocation_ids) == 0 || length(var.eip_allocation_ids) == var.eips_per_az * length(var.public_subnet_ids)
      error_message = "eip_allocation_ids must hold eips_per_az allocations for each public subnet."
    }
    precondition {
      condition     = var.desired_capacity >= length(var.public_subnet_ids)
      error_message = "desired_capacity must be at least the number of public subnets: a zone with no gateway drops its traffic."
    }
  }

  depends_on = [aws_s3_bucket_public_access_block.template]
}
