terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    oci = {
      source = "oracle/oci"
    }
  }
}

# Usuario IAM de mínimo privilegio: los nodos fuera de AWS solo pueden leer la pre-auth key
resource "aws_iam_user" "ssm_reader" {
  name = "z3nvpn-oci-ssm-reader-${var.environment}"
}

resource "aws_iam_access_key" "ssm_reader" {
  user = aws_iam_user.ssm_reader.name
}

resource "aws_iam_user_policy" "ssm_reader" {
  name = "z3nvpn-oci-ssm-read-only-${var.environment}"
  user = aws_iam_user.ssm_reader.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameter"]
      Resource = var.ssm_param_arn
    }]
  })
}

# La máquina gratuita AMD solo existe en una de las zonas de la región: se busca en cuál
data "oci_identity_availability_domains" "region" {
  compartment_id = var.oci_compartment_id
}

data "oci_core_shapes" "por_zona" {
  count               = length(data.oci_identity_availability_domains.region.availability_domains)
  compartment_id      = var.oci_compartment_id
  availability_domain = data.oci_identity_availability_domains.region.availability_domains[count.index].name
}

# Última Ubuntu 24.04 compatible con la forma elegida (así no hay que copiar el OCID a mano)
data "oci_core_images" "ubuntu" {
  compartment_id           = var.oci_compartment_id
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = var.shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

locals {
  zonas_con_forma = [
    for i, formas in data.oci_core_shapes.por_zona :
    data.oci_identity_availability_domains.region.availability_domains[i].name
    if contains(formas.shapes[*].name, var.shape)
  ]
  zona = contains(local.zonas_con_forma, var.oci_ad_name) ? var.oci_ad_name : try(local.zonas_con_forma[0], var.oci_ad_name)
}

# Si no hay hueco ("Out of host capacity"), el resto de la infraestructura no depende de esto
resource "oci_core_instance" "oci_exit_node" {
  count               = var.node_count
  availability_domain = local.zona
  compartment_id      = var.oci_compartment_id
  display_name        = format("%s-%02d", var.location_slug, count.index + 1)
  shape               = var.shape

  # Solo las formas "Flex" (Ampere) dejan elegir tamaño
  dynamic "shape_config" {
    for_each = endswith(var.shape, ".Flex") ? [1] : []
    content {
      ocpus         = 1
      memory_in_gbs = 6
    }
  }

  create_vnic_details {
    subnet_id        = var.oci_public_subnet_id
    assign_public_ip = true
  }

  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ubuntu.images[0].id
  }

  metadata = {
    user_data = base64encode(replace(templatefile("${path.module}/../plantillas/exit-node-user-data.sh.tftpl", {
      script = replace(file("${path.module}/../../scripts/exit-node.sh"), "\r\n", "\n")
      entorno = {
        Z3N_DOMINIO           = var.domain_name
        Z3N_NOMBRE            = format("%s-%02d", var.location_slug, count.index + 1)
        Z3N_SSM_PARAM         = var.ssm_param_name
        Z3N_SSM_REGION        = var.ssm_region
        AWS_ACCESS_KEY_ID     = aws_iam_access_key.ssm_reader.id
        AWS_SECRET_ACCESS_KEY = aws_iam_access_key.ssm_reader.secret
      }
    }), "\r\n", "\n"))
  }
}
