terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    oci = {
      source  = "oracle/oci"
      version = "~> 6.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

# Región Principal AWS (Virginia - Shared, Control Plane y Exit Node VA)
provider "aws" {
  alias  = "virginia"
  region = "us-east-1"
}

# Región Secundaria AWS (Oregon - Exit Node OR)
provider "aws" {
  alias  = "oregon"
  region = "us-west-2"
}

# Oracle Cloud (Exit Node Europa Always Free)
provider "oci" {
  tenancy_ocid     = var.oci_tenancy_ocid
  user_ocid        = var.oci_user_ocid
  fingerprint      = var.oci_fingerprint
  private_key_path = var.oci_private_key_path
  region           = var.oci_region
}

# Cloudflare (Dominio raíz y delegación NS hacia Route 53)
provider "cloudflare" {
  api_token = var.cloudflare_api_token
}
