terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

provider "aws" {
  region = "us-east-2"

  default_tags {
    tags = { Project = local.name }
  }
}

locals {
  name = "payments-ledger-api"

  # Increase to generate a new database password and API key on the next apply.
  secrets_version = 1
}

# Use the network that comes with every AWS account.
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# The app wears this security group so the database can recognise it.
# Express Mode adds its own group that lets the load balancer reach the app.
resource "aws_security_group" "app" {
  name        = "${local.name}-app"
  description = "Ledger API containers"
  vpc_id      = data.aws_vpc.default.id
}

resource "aws_vpc_security_group_egress_rule" "app_outbound" {
  security_group_id = aws_security_group.app.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
