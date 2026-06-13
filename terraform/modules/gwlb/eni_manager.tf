# ---------------------------------------------------------------------------
# ENI Manager Lambda
#
# Attaches a public ENI + EIP to each NAT instance on launch. Dual-ENI is
# required: the instances live in private subnets whose default route is the
# GWLB endpoint, so a single-ENI instance would have to egress through the
# very fleet it belongs to before it is a healthy target (a deadlock). The
# public ENI at device index 1 gives each instance a direct IGW path.
# Cleans up ENIs and auto-allocated EIPs on terminate; user-provided EIPs
# are disassociated but never released.
# ---------------------------------------------------------------------------
data "archive_file" "eni_manager" {
  type        = "zip"
  source_file = "${path.module}/lambda/eni_manager.py"
  output_path = "${path.module}/lambda/eni_manager.zip"
}

resource "aws_cloudwatch_log_group" "eni_manager" {
  name              = "/aws/lambda/${var.name}-eni-manager"
  retention_in_days = 7
}

resource "aws_iam_role" "eni_manager" {
  name_prefix = "${var.name}-eni-"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "eni_manager_logs" {
  name = "LambdaLogs"
  role = aws_iam_role.eni_manager.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogStream",
        "logs:PutLogEvents",
      ]
      Resource = "${aws_cloudwatch_log_group.eni_manager.arn}:*"
    }]
  })
}

resource "aws_iam_role_policy" "eni_manager" {
  name = "ManageENIs"
  role = aws_iam_role.eni_manager.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ec2:CreateNetworkInterface",
          "ec2:DeleteNetworkInterface",
          "ec2:DescribeNetworkInterfaces",
          "ec2:AttachNetworkInterface",
          "ec2:DetachNetworkInterface",
          "ec2:ModifyNetworkInterfaceAttribute",
          "ec2:DescribeInstances",
          "ec2:DescribeSubnets",
          "ec2:DescribeAddresses",
          "ec2:AllocateAddress",
          "ec2:ReleaseAddress",
          "ec2:AssociateAddress",
          "ec2:DisassociateAddress",
          "ec2:CreateTags",
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "autoscaling:CompleteLifecycleAction",
          "autoscaling:DescribeAutoScalingGroups",
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "elasticloadbalancing:DeregisterTargets",
          "elasticloadbalancing:DescribeTargetHealth",
        ]
        Resource = "*"
      },
    ]
  })
}

resource "aws_lambda_function" "eni_manager" {
  function_name = "${var.name}-eni-manager"
  runtime       = "python3.12"
  handler       = "eni_manager.handler"
  role          = aws_iam_role.eni_manager.arn
  # Generous timeout: terminate-time EIP migration polls ENI detachment.
  timeout = 600

  filename         = data.archive_file.eni_manager.output_path
  source_code_hash = data.archive_file.eni_manager.output_base64sha256

  environment {
    variables = {
      PUBLIC_SUBNETS        = join(",", var.public_subnet_ids)
      PUBLIC_SECURITY_GROUP = aws_security_group.public_eni.id
      STACK_NAME            = var.name
      EIP_ALLOCATION_IDS    = join(",", var.eip_allocation_ids)
      EIPS_PER_AZ           = tostring(var.eips_per_az)
      TARGET_GROUP_ARN      = aws_lb_target_group.this.arn
      ASG_NAME              = local.asg_name
    }
  }

  # Create the log group first so the scoped logs policy has a target and
  # Lambda does not implicitly create an unmanaged group.
  depends_on = [
    aws_cloudwatch_log_group.eni_manager,
    aws_iam_role_policy.eni_manager_logs,
    aws_iam_role_policy.eni_manager,
  ]
}

resource "aws_cloudwatch_event_rule" "eni_lifecycle" {
  name        = "${var.name}-eni-lifecycle"
  description = "Routes ASG lifecycle actions to the ENI manager"

  event_pattern = jsonencode({
    source = ["aws.autoscaling"]
    detail-type = [
      "EC2 Instance-launch Lifecycle Action",
      "EC2 Instance-terminate Lifecycle Action",
    ]
    detail = {
      AutoScalingGroupName = [local.asg_name]
    }
  })
}

resource "aws_cloudwatch_event_target" "eni_manager" {
  rule      = aws_cloudwatch_event_rule.eni_lifecycle.name
  target_id = "ENIManager"
  arn       = aws_lambda_function.eni_manager.arn
}

resource "aws_lambda_permission" "eni_manager" {
  function_name = aws_lambda_function.eni_manager.function_name
  action        = "lambda:InvokeFunction"
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.eni_lifecycle.arn
}
