# The gateway is the released CloudFormation template, deployed as a stack. The
# template carries custom resources and Lambda functions that a Terraform copy
# could not keep identical, so this module passes parameters and nothing else.

locals {
  template_path = "${path.module}/../../../cloudformation/nat-metaphor-gateway.yml"
  route_tables  = concat(var.private_route_table_ids, ["", "", "", "", "", ""])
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
  key    = "nat-metaphor-gateway-${filemd5(local.template_path)}.yml"
  source = local.template_path
}

resource "aws_cloudformation_stack" "gateway" {
  name         = var.name
  template_url = "https://${aws_s3_bucket.template.bucket_regional_domain_name}/${aws_s3_object.template.key}"
  capabilities = ["CAPABILITY_IAM"]
  tags         = var.tags

  parameters = {
    VpcId                       = var.vpc_id
    PublicSubnetId              = var.public_subnet_id
    PrivateRouteTable1          = local.route_tables[0]
    PrivateRouteTable2          = local.route_tables[1]
    PrivateRouteTable3          = local.route_tables[2]
    PrivateRouteTable4          = local.route_tables[3]
    PrivateRouteTable5          = local.route_tables[4]
    PrivateRouteTable6          = local.route_tables[5]
    EipAllocationId             = var.eip_allocation_id
    GatewayVersion              = var.gateway_version
    InstanceType                = var.instance_type
    EnableCloudWatch            = tostring(var.enable_cloudwatch)
    LogRetentionDays            = tostring(var.log_retention_days)
    WarpTokenParameterPrefix    = var.warp_token_parameter_prefix
    WarpClientCidrs             = join(",", var.warp_client_cidrs)
    EnableWarpIngressSnat       = tostring(var.enable_warp_ingress_snat)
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

  depends_on = [aws_s3_bucket_public_access_block.template]
}
