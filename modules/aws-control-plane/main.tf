data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# 1. VPC del Control Plane (2 Subredes Públicas para NLB/NAT + 2 Privadas Multi-AZ para ECS y RDS)
resource "aws_vpc" "cp_vpc" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "vpc-control-plane-${var.environment}" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.cp_vpc.id
  tags   = { Name = "igw-control-plane-${var.environment}" }
}

resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.cp_vpc.id
  cidr_block              = cidrsubnet("10.0.0.0/16", 8, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true

  tags = { Name = "subnet-cp-pub-${count.index + 1}" }
}

resource "aws_subnet" "private" {
  count             = 2
  vpc_id            = aws_vpc.cp_vpc.id
  cidr_block        = cidrsubnet("10.0.0.0/16", 8, count.index + 10)
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = { Name = "subnet-cp-priv-${count.index + 1}" }
}

resource "aws_eip" "nat" {
  domain = "vpc"
  tags   = { Name = "eip-nat-cp-${var.environment}" }
}

# NAT Gateway de la primera zona (con nat_por_az = false es el único: más barato, punto único de fallo)
resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id
  depends_on    = [aws_internet_gateway.igw]

  tags = { Name = "nat-cp-${var.environment}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.cp_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = { Name = "rt-cp-pub-${var.environment}" }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.cp_vpc.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }

  tags = { Name = "rt-cp-priv-${var.environment}" }
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  count          = 2
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = var.nat_por_az && count.index == 1 ? aws_route_table.private_b[0].id : aws_route_table.private.id
}

# Segundo NAT (nat_por_az = true): cada zona privada sale por el suyo, así la caída de una zona
# no deja al control plane sin Internet
resource "aws_eip" "nat_b" {
  count  = var.nat_por_az ? 1 : 0
  domain = "vpc"
  tags   = { Name = "eip-nat-cp-b-${var.environment}" }
}

resource "aws_nat_gateway" "nat_b" {
  count         = var.nat_por_az ? 1 : 0
  allocation_id = aws_eip.nat_b[0].id
  subnet_id     = aws_subnet.public[1].id
  depends_on    = [aws_internet_gateway.igw]

  tags = { Name = "nat-cp-b-${var.environment}" }
}

resource "aws_route_table" "private_b" {
  count  = var.nat_por_az ? 1 : 0
  vpc_id = aws_vpc.cp_vpc.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat_b[0].id
  }

  tags = { Name = "rt-cp-priv-b-${var.environment}" }
}

# VPC Flow Logs del Control Plane a S3
resource "aws_flow_log" "cp_vpc_logs" {
  count                = var.registros_s3 ? 1 : 0
  vpc_id               = aws_vpc.cp_vpc.id
  traffic_type         = "ALL"
  log_destination_type = "s3"
  log_destination      = "${var.audit_logs_bucket_arn}/vpc-flow-logs/control-plane/"
}

# 2. Security Groups (ECS Headscale, RDS PostgreSQL, EFS)
resource "aws_security_group" "ecs_headscale" {
  name        = "z3nvpn-ecs-headscale-${var.environment}"              # AWS no admite nombres que empiecen por "sg-"
  description = "Trafico HTTP/TS2021 desde NLB hacia Headscale en ECS" # EC2 solo admite ASCII
  vpc_id      = aws_vpc.cp_vpc.id

  ingress {
    description = "Headscale API/TS2021 (NLB TLS termination)"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "rds" {
  name        = "z3nvpn-rds-headscale-${var.environment}"
  description = "Acceso PostgreSQL solo desde ECS Headscale"
  vpc_id      = aws_vpc.cp_vpc.id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs_headscale.id]
  }
}

resource "aws_security_group" "efs" {
  name        = "z3nvpn-efs-headscale-${var.environment}"
  description = "Acceso NFS solo desde ECS Headscale"
  vpc_id      = aws_vpc.cp_vpc.id

  ingress {
    from_port       = 2049
    to_port         = 2049
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs_headscale.id]
  }
}

# 3. Network Load Balancer (TLS + ACM) para preservar Upgrade: tailscale-control-protocol (/ts2021)
resource "aws_lb" "headscale_nlb" {
  name               = "nlb-headscale-${var.environment}"
  internal           = false
  load_balancer_type = "network"
  subnets            = aws_subnet.public[*].id

  # Solo hay una tarea, en una de las dos zonas: sin esto, la IP del NLB en la otra zona no tiene
  # a quién enviar y los clientes que la tengan guardada no conectan
  enable_cross_zone_load_balancing = true

  dynamic "access_logs" {
    for_each = var.registros_s3 ? [1] : []
    content {
      bucket  = var.audit_logs_bucket_id
      prefix  = "nlb-control-plane"
      enabled = true
    }
  }
}

resource "aws_lb_target_group" "headscale_tg" {
  name        = "tg-headscale-${var.environment}"
  port        = 8080
  protocol    = "TCP"
  vpc_id      = aws_vpc.cp_vpc.id
  target_type = "ip"

  # Solo hay una tarea: ECS no arranca la nueva hasta que el NLB suelta la vieja (por defecto, 300 s)
  deregistration_delay = 30

  health_check {
    protocol = "HTTP"
    path     = "/health"
    port     = "8080"
  }
}

resource "aws_lb_listener" "headscale_tls" {
  load_balancer_arn = aws_lb.headscale_nlb.arn
  port              = 443
  protocol          = "TLS"
  certificate_arn   = var.acm_cert_arn
  alpn_policy       = "None"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.headscale_tg.arn
  }
}

# 4. Base de datos para Headscale: RDS PostgreSQL Multi-AZ (db_aurora = false) o Aurora Serverless v2
resource "aws_db_subnet_group" "headscale" {
  name       = "db-subnets-headscale-${var.environment}"
  subnet_ids = aws_subnet.private[*].id
}

# Contraseña generada por Terraform (se consulta con: terraform output -raw db_password)
resource "random_password" "db" {
  length  = 24
  special = false # RDS no admite / @ " ni espacios
}

locals {
  db_password = var.db_password != null ? var.db_password : random_password.db.result
}

# Secretos en SSM SecureString: ECS los inyecta como variables de entorno, no van en la task definition
resource "aws_ssm_parameter" "db_password" {
  name  = "/z3nvpn/${var.environment}/db_password"
  type  = "SecureString"
  value = local.db_password
}

resource "aws_ssm_parameter" "oidc_client_secret" {
  name  = "/z3nvpn/${var.environment}/oidc_client_secret"
  type  = "SecureString"
  value = var.cognito_client_secret
}

# PostgreSQL 16 exige SSL por defecto (rds.force_ssl=1)
resource "aws_db_instance" "headscale" {
  count                  = var.db_aurora ? 0 : 1
  identifier             = "db-headscale-${var.environment}"
  engine                 = "postgres"
  engine_version         = "16"
  instance_class         = var.db_instance_class
  db_name                = "headscale"
  username               = "headscale"
  password               = local.db_password
  multi_az               = true # primaria + standby en otra AZ (sin lecturas en la standby)
  db_subnet_group_name   = aws_db_subnet_group.headscale.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false

  # Disco: 20 GB (mínimo) con crecimiento automático hasta 50 GB; gp2 por el límite del Learner Lab
  storage_type          = "gp2"
  allocated_storage     = 20
  max_allocated_storage = 50
  storage_encrypted     = true

  # El Learner Lab no admite Enhanced Monitoring
  monitoring_interval          = 0
  performance_insights_enabled = false

  backup_retention_period = 1    # copias automáticas y recuperación a un instante (1 día)
  apply_immediately       = true # demo: los cambios no esperan a la ventana de mantenimiento
  skip_final_snapshot     = true # demo: permite destroy limpio
}

# Aurora Serverless v2: sube y baja de potencia sola entre db_acu_min y db_acu_max (1 ACU = 2 GB de RAM)
resource "aws_rds_cluster_parameter_group" "headscale" {
  count  = var.db_aurora ? 1 : 0
  name   = "aurora-headscale-${var.environment}"
  family = "aurora-postgresql16"

  parameter {
    name  = "rds.force_ssl" # en Aurora PostgreSQL 16 no viene activado
    value = "1"
  }
}

resource "aws_rds_cluster" "headscale" {
  count                           = var.db_aurora ? 1 : 0
  cluster_identifier              = "aurora-headscale-${var.environment}"
  engine                          = "aurora-postgresql"
  engine_version                  = var.db_aurora_version
  database_name                   = "headscale"
  master_username                 = "headscale"
  master_password                 = local.db_password
  db_subnet_group_name            = aws_db_subnet_group.headscale.name
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.headscale[0].name
  vpc_security_group_ids          = [aws_security_group.rds.id]
  storage_encrypted               = true
  backup_retention_period         = 1
  apply_immediately               = true
  skip_final_snapshot             = true # demo: permite destroy limpio

  # Solo para crear el clúster a partir de una copia de la base anterior (migración)
  snapshot_identifier = var.db_snapshot_identifier

  serverlessv2_scaling_configuration {
    min_capacity = var.db_acu_min
    max_capacity = var.db_acu_max
  }

  lifecycle {
    ignore_changes = [snapshot_identifier] # quitar la variable después no debe recrear la base
  }
}

# Dos instancias en zonas distintas: escritora y réplica. Con promotion_tier 0 y 1 la réplica
# crece a la par que la escritora y puede relevarla
resource "aws_rds_cluster_instance" "headscale" {
  count               = var.db_aurora ? 2 : 0
  identifier          = "aurora-headscale-${var.environment}-${count.index + 1}"
  cluster_identifier  = aws_rds_cluster.headscale[0].id
  engine              = aws_rds_cluster.headscale[0].engine
  engine_version      = aws_rds_cluster.headscale[0].engine_version
  instance_class      = "db.serverless"
  availability_zone   = aws_subnet.private[count.index].availability_zone
  promotion_tier      = count.index
  publicly_accessible = false
  apply_immediately   = true
}

# 5. EFS para persistir la clave privada Noise del servidor Headscale entre reinicios de Fargate
resource "aws_efs_file_system" "headscale" {
  creation_token = "efs-headscale-${var.environment}"
  encrypted      = true
  tags           = { Name = "efs-headscale-${var.environment}" }
}

resource "aws_efs_mount_target" "headscale" {
  count           = 2
  file_system_id  = aws_efs_file_system.headscale.id
  subnet_id       = aws_subnet.private[count.index].id
  security_groups = [aws_security_group.efs.id]
}

# 6. ECS Fargate: Headscale Control Plane
resource "aws_cloudwatch_log_group" "headscale" {
  name              = "/ecs/headscale-${var.environment}"
  retention_in_days = 14
}

# Roles: en Learner Lab se usa el preexistente (var.lab_role_name); en cuenta propia se crean
locals {
  crear_roles        = var.lab_role_name == null
  execution_role_arn = local.crear_roles ? aws_iam_role.ecs_execution[0].arn : data.aws_iam_role.lab[0].arn
  task_role_arn      = local.crear_roles ? aws_iam_role.ecs_task[0].arn : data.aws_iam_role.lab[0].arn
}

data "aws_iam_role" "lab" {
  count = local.crear_roles ? 0 : 1
  name  = var.lab_role_name
}

resource "aws_iam_role" "ecs_execution" {
  count = local.crear_roles ? 1 : 0
  name  = "role-ecs-headscale-exec-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  count      = local.crear_roles ? 1 : 0
  role       = aws_iam_role.ecs_execution[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "ecs_execution_secrets" {
  count = local.crear_roles ? 1 : 0
  name  = "policy-ecs-headscale-secrets-${var.environment}"
  role  = aws_iam_role.ecs_execution[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["ssm:GetParameters"]
      Resource = concat(
        [aws_ssm_parameter.db_password.arn, aws_ssm_parameter.oidc_client_secret.arn],
        var.clave_noise_origen_arn == null ? [] : [var.clave_noise_origen_arn]
      )
    }]
  })
}

resource "aws_iam_role" "ecs_task" {
  count = local.crear_roles ? 1 : 0
  name  = "role-ecs-headscale-task-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "ecs_task_ssm" {
  count = local.crear_roles ? 1 : 0
  name  = "policy-ecs-headscale-ssm-${var.environment}"
  role  = aws_iam_role.ecs_task[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:PutParameter"]
      Resource = concat([var.ssm_authkey_param_arn], var.clave_noise_copia_region == null ? [] : [var.clave_noise_copia_arn])
    }]
  })
}

resource "aws_ecs_cluster" "control_plane" {
  name = "ecs-headscale-${var.environment}"
}

locals {
  # Política de Headscale: aprueba sola las rutas de exit node del usuario "exit-nodes".
  # Clientes aislados entre sí: solo pueden salir a Internet a través de un exit node.
  #  - autogroup:internet = direcciones públicas (excluye la tailnet, redes privadas y 169.254/16)
  #  - tag:exit-node:0    = hace visible el exit node sin abrir ninguno de sus servicios
  headscale_acl_hujson = jsonencode({
    tagOwners = { "tag:exit-node" = ["exit-nodes"] }
    acls = [
      { action = "accept", src = ["*"], dst = ["autogroup:internet:*"] },
      { action = "accept", src = ["*"], dst = ["tag:exit-node:0"] }
    ]
    autoApprovers = { exitNode = ["exit-nodes", "tag:exit-node"] }
  })

  # Sin contraseñas aquí: llegan por HEADSCALE_DATABASE_POSTGRES_PASS y HEADSCALE_OIDC_CLIENT_SECRET
  headscale_config_yaml = <<-YAML
    server_url: https://${coalesce(var.vpn_fqdn, "vpn.${var.domain_name}")}
    listen_addr: 0.0.0.0:8080
    metrics_listen_addr: 127.0.0.1:9090
    noise:
      private_key_path: /var/lib/headscale/noise_private.key
    # Los exit nodes se registran como efímeros: si uno lleva este tiempo desconectado, se borra de la lista.
    # Es menor que lo que tarda el Auto Scaling en reponerlo, así el nuevo conserva el nombre.
    ephemeral_node_inactivity_timeout: 3m
    prefixes:
      v4: 100.64.0.0/10
      v6: fd7a:115c:a1e0::/48
      allocation: sequential
    database:
      type: postgres
      postgres:
        host: ${var.db_aurora ? aws_rds_cluster.headscale[0].endpoint : aws_db_instance.headscale[0].address}
        port: 5432
        name: headscale
        user: headscale
        ssl: require
    policy:
      mode: file
      path: /etc/headscale/acl.hujson
    derp:
      server:
        enabled: false
      urls:
        - https://controlplane.tailscale.com/derpmap/default
      paths: []
      auto_update_enabled: true
      update_frequency: 24h
    dns:
      magic_dns: true
      base_domain: vpn.internal
      override_local_dns: false
      nameservers:
        global:
          - 1.1.1.1
          - 8.8.8.8
    oidc:
      only_start_if_oidc_is_available: false
      issuer: "${var.cognito_issuer_url}"
      client_id: "${var.cognito_client_id}"
      scope: ["openid", "profile", "email"]
      # Hay que volver a iniciar sesión cada 24 h: una baja en Cognito se aplica como mucho en un día.
      # No afecta a los exit nodes, que se registran con pre-auth key.
      expiry: 24h
  YAML
}

# Los scripts de los contenedores están en scripts/headscale/ (se quitan los finales de línea de Windows)
locals {
  script = {
    for nombre in ["preparar-config", "arrancar", "publicar-clave"] :
    nombre => replace(file("${path.module}/../../scripts/headscale/${nombre}.sh"), "\r\n", "\n")
  }
}

resource "aws_ecs_task_definition" "headscale" {
  family                   = "headscale-${var.environment}"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = local.execution_role_arn
  task_role_arn            = local.task_role_arn

  depends_on = [
    aws_iam_role_policy_attachment.ecs_execution,
    aws_iam_role_policy.ecs_execution_secrets,
    aws_iam_role_policy.ecs_task_ssm
  ]

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  volume {
    name = "headscale-config"
  }

  volume {
    name = "headscale-shared"
  }

  volume {
    name = "headscale-data"
    efs_volume_configuration {
      file_system_id     = aws_efs_file_system.headscale.id
      transit_encryption = "ENABLED"
    }
  }

  container_definitions = jsonencode([
    {
      name      = "config-init"
      image     = "public.ecr.aws/docker/library/busybox:1.36"
      essential = false
      command   = ["sh", "-c", local.script["preparar-config"]]
      environment = [
        { name = "CONFIG_B64", value = base64encode(local.headscale_config_yaml) },
        { name = "ACL_B64", value = base64encode(local.headscale_acl_hujson) }
      ]
      mountPoints = [{
        sourceVolume  = "headscale-config"
        containerPath = "/etc/headscale"
      }]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.headscale.name
          awslogs-region        = data.aws_region.current.name
          awslogs-stream-prefix = "config-init"
        }
      }
    },
    {
      name       = "headscale"
      image      = var.headscale_image
      essential  = true
      entryPoint = ["/busybox/sh", "-c"] # la imagen -debug no tiene /bin/sh
      secrets = concat([
        { name = "HEADSCALE_DATABASE_POSTGRES_PASS", valueFrom = aws_ssm_parameter.db_password.arn },
        { name = "HEADSCALE_OIDC_CLIENT_SECRET", valueFrom = aws_ssm_parameter.oidc_client_secret.arn }
      ], var.clave_noise_origen_arn == null ? [] : [{ name = "CLAVE_NOISE", valueFrom = var.clave_noise_origen_arn }])
      command = [local.script["arrancar"]]
      dependsOn = [{
        containerName = "config-init"
        condition     = "COMPLETE"
      }]
      portMappings = [{
        containerPort = 8080
        protocol      = "tcp"
      }]
      mountPoints = [
        {
          sourceVolume  = "headscale-config"
          containerPath = "/etc/headscale"
          readOnly      = true
        },
        {
          sourceVolume  = "headscale-data"
          containerPath = "/var/lib/headscale"
        },
        {
          sourceVolume  = "headscale-shared"
          containerPath = "/shared"
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.headscale.name
          awslogs-region        = data.aws_region.current.name
          awslogs-stream-prefix = "headscale"
        }
      }
    },
    {
      name       = "authkey-publisher"
      image      = "public.ecr.aws/aws-cli/aws-cli:latest"
      essential  = false
      entryPoint = ["/bin/sh", "-c"]
      command    = [local.script["publicar-clave"]]
      environment = concat([
        { name = "REGION_CLAVE", value = data.aws_region.current.name },
        { name = "PARAMETRO_CLAVE", value = var.ssm_authkey_param_name }
        ], var.clave_noise_copia_region == null ? [] : [
        { name = "REGION_DR", value = var.clave_noise_copia_region },
        { name = "PARAMETRO_NOISE", value = var.clave_noise_copia_nombre }
      ])
      dependsOn = [{
        containerName = "config-init"
        condition     = "COMPLETE"
      }]
      mountPoints = [{
        sourceVolume  = "headscale-shared"
        containerPath = "/shared"
        readOnly      = true
      }]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.headscale.name
          awslogs-region        = data.aws_region.current.name
          awslogs-stream-prefix = "authkey-publisher"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "headscale" {
  name            = "svc-headscale-${var.environment}"
  cluster         = aws_ecs_cluster.control_plane.id
  task_definition = aws_ecs_task_definition.headscale.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  # Headscale no admite réplicas: en un despliegue se para la tarea vieja antes de arrancar la nueva
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100
  health_check_grace_period_seconds  = 60

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_headscale.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.headscale_tg.arn
    container_name   = "headscale"
    container_port   = 8080
  }

  depends_on = [
    aws_lb_listener.headscale_tls,
    aws_efs_mount_target.headscale,
    aws_db_instance.headscale,
    aws_rds_cluster_instance.headscale
  ]
}
