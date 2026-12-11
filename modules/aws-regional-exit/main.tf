data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_ami" "ubuntu_arm" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-arm64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# 1. Red Regional (VPC + 2 Subredes Públicas Multi-AZ)
resource "aws_vpc" "exit_vpc" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "vpc-exit-${var.location_slug}" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.exit_vpc.id
  tags   = { Name = "igw-exit-${var.location_slug}" }
}

resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.exit_vpc.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true

  tags = { Name = "subnet-pub-${var.location_slug}-${count.index + 1}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.exit_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = { Name = "rt-pub-${var.location_slug}" }
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Envío de VPC Flow Logs directamente a S3 (transición a Glacier a los 30 días)
resource "aws_flow_log" "vpc_logs" {
  vpc_id               = aws_vpc.exit_vpc.id
  traffic_type         = "ALL"
  log_destination_type = "s3"
  log_destination      = "${var.audit_logs_bucket_arn}/vpc-flow-logs/${var.location_slug}/"
}

# 2. Security Group del Exit Node (WireGuard directo UDP/41641 + salida total)
resource "aws_security_group" "gateway" {
  name        = "z3nvpn-exit-${var.location_slug}"
  description = "Trafico WireGuard/Tailscale para Exit Node ${var.location_slug}" # EC2 solo admite ASCII
  vpc_id      = aws_vpc.exit_vpc.id

  ingress {
    description = "Tailscale WireGuard UDP directo"
    from_port   = 41641
    to_port     = 41641
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  dynamic "ingress" {
    for_each = var.ssh_key_name != "" ? [1] : []
    content {
      description = "SSH opcional de emergencia"
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "sg-exit-${var.location_slug}" }
}

# 2.5 IAM Instance Profile de mínimo privilegio (solo lectura del parámetro SSM de authkey)
# En Learner Lab no se crea: se usa var.instance_profile_name (LabInstanceProfile)
locals {
  crear_perfil     = var.instance_profile_name == null
  instance_profile = local.crear_perfil ? aws_iam_instance_profile.exit_node[0].name : var.instance_profile_name
}

resource "aws_iam_role" "exit_node" {
  count = local.crear_perfil ? 1 : 0
  name  = "role-exit-ssm-${var.location_slug}-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "exit_node_ssm" {
  count = local.crear_perfil ? 1 : 0
  name  = "policy-exit-ssm-${var.location_slug}-${var.environment}"
  role  = aws_iam_role.exit_node[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameter"]
      Resource = var.ssm_param_arn
    }]
  })
}

resource "aws_iam_instance_profile" "exit_node" {
  count = local.crear_perfil ? 1 : 0
  name  = "profile-exit-ssm-${var.location_slug}-${var.environment}"
  role  = aws_iam_role.exit_node[0].name
}

# 3. Launch Template + ASG de 1 instancia Multi-AZ
# Permite cambiar el tipo de instancia (instance_type) o relanzar automáticamente en otra AZ si cae
resource "aws_launch_template" "gateway" {
  name_prefix   = "lt-exit-${var.location_slug}-"
  image_id      = data.aws_ami.ubuntu_arm.id
  instance_type = var.instance_type
  key_name      = var.ssh_key_name != "" ? var.ssh_key_name : null

  iam_instance_profile {
    name = local.instance_profile
  }

  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.gateway.id]
  }

  user_data = base64encode(replace(templatefile("${path.module}/../plantillas/exit-node-user-data.sh.tftpl", {
    # sin servidor_url el script queda intacto, para no recrear nodos ya desplegados
    script = replace(replace(file("${path.module}/../../scripts/exit-node.sh"), "\r\n", "\n"),
    "https://vpn.$Z3N_DOMINIO", var.servidor_url == null ? "https://vpn.$Z3N_DOMINIO" : var.servidor_url)
    entorno = {
      Z3N_DOMINIO    = var.domain_name
      Z3N_NOMBRE     = "${var.location_slug}-${var.desired_capacity == 1 ? "01" : "auto"}"
      Z3N_SSM_PARAM  = var.ssm_param_name
      Z3N_SSM_REGION = var.ssm_region
    }
  }), "\r\n", "\n"))

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "gateway-${var.location_slug}"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_autoscaling_group" "gateway_asg" {
  name                      = "asg-exit-${var.location_slug}"
  min_size                  = 1
  max_size                  = max(1, var.desired_capacity)
  desired_capacity          = var.desired_capacity
  vpc_zone_identifier       = aws_subnet.public[*].id
  health_check_type         = "EC2"
  health_check_grace_period = 120
  enabled_metrics           = ["GroupInServiceInstances"] # para la alarma de nodo caído

  launch_template {
    id      = aws_launch_template.gateway.id
    version = aws_launch_template.gateway.latest_version
  }

  # Un cambio de user_data sustituye el grupo entero, y con él las instancias. No se usa
  # instance_refresh porque el Learner Lab prohíbe autoscaling:StartInstanceRefresh.
  lifecycle {
    replace_triggered_by = [aws_launch_template.gateway.latest_version]
  }

  tag {
    key                 = "Name"
    value               = "gateway-${var.location_slug}"
    propagate_at_launch = true
  }
}
