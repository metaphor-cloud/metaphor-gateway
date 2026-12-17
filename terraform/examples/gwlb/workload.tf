# Optional: one instance per zone with no public address. Each can register with Systems
# Manager only by going out through the gateway.

data "aws_ssm_parameter" "al2023" {
  count = var.create_test_workload ? 1 : 0
  name  = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

resource "aws_iam_role" "workload" {
  count = var.create_test_workload ? 1 : 0
  name  = "${var.name}-workload"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "workload" {
  count      = var.create_test_workload ? 1 : 0
  role       = aws_iam_role.workload[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "workload" {
  count = var.create_test_workload ? 1 : 0
  name  = "${var.name}-workload"
  role  = aws_iam_role.workload[0].name
}

resource "aws_security_group" "workload" {
  count       = var.create_test_workload ? 1 : 0
  name        = "${var.name}-workload"
  description = "Test workload: outbound only"
  vpc_id      = aws_vpc.this.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "workload" {
  count                  = var.create_test_workload ? var.az_count : 0
  ami                    = data.aws_ssm_parameter.al2023[0].value
  instance_type          = "t4g.nano"
  subnet_id              = aws_subnet.private[count.index].id
  vpc_security_group_ids = [aws_security_group.workload[0].id]
  iam_instance_profile   = aws_iam_instance_profile.workload[0].name
  tags                   = { Name = "${var.name}-workload-${local.azs[count.index]}" }

  metadata_options {
    http_tokens = "required"
  }

  depends_on = [module.gateway, aws_route_table_association.private]
}
