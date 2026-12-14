# KN04: Netzwerk als Code (Gruppe A)

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws" # Provider für AWS
      version = "~> 6.0"        # nur Version 6.x
    }
  }
}

provider "aws" {
  region = "us-east-1" # Learner Lab läuft nur in us-east-1
}

# Gruppen-Parameter an einem Ort (Gruppe A)
locals {
  gruppe     = "A"
  subnet     = "172.31.101.0/24" # mein Gruppen-Subnetz
  ip_web     = "172.31.101.10"   # feste private IP Webserver
  ip_intern  = "172.31.101.20"   # feste private IP Datenbankserver (intern)
  ami_ubuntu = "ami-0389f259f4c545f2e" # Ubuntu Server 26.04 in us-east-1
}

# Datenquelle: liest die bestehende Standard-VPC, erstellt nichts
data "aws_vpc" "default" {
  default = true
}

# Mein eigenes Subnetz in der Standard-VPC
resource "aws_subnet" "kn04" {
  vpc_id                  = data.aws_vpc.default.id # ID der Standard-VPC aus der Datenquelle
  cidr_block              = local.subnet
  availability_zone       = "us-east-1a" # fest, in us-east-1e gibt es kein t3.micro
  map_public_ip_on_launch = true # Instanzen bekommen eine öffentliche IP (sonst kein SSH)

  tags = { Name = "Sub-KN04-${local.gruppe}" }
}

# SG-Web: Webserver, von aussen erreichbar
resource "aws_security_group" "web" {
  name        = "SG-Web-KN04-${local.gruppe}"
  description = "Webserver: SSH und HTTP von ueberall"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH von ueberall"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP von ueberall"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress { # ausgehend alles erlaubt (apt update usw.)
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "SG-Web-KN04-${local.gruppe}" }
}

# SG-Intern: Datenbankserver, Datenbank-Port nur vom Webserver
resource "aws_security_group" "intern" {
  name        = "SG-Intern-KN04-${local.gruppe}"
  description = "Datenbankserver: SSH von ueberall, 3306 nur von SG-Web"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH von ueberall (Administration)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description     = "MySQL/MariaDB nur von SG-Web"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.web.id] # Quelle ist die SG-Web, kein IP-Bereich
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "SG-Intern-KN04-${local.gruppe}" }
}

# Webserver
resource "aws_instance" "web" {
  ami                         = local.ami_ubuntu
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.kn04.id # in meinem Subnetz
  private_ip                  = local.ip_web       # feste private IP
  vpc_security_group_ids      = [aws_security_group.web.id]
  user_data                   = file("cloud-init-web.yaml") # Template + apache2
  user_data_replace_on_change = true                        # cloud-init läuft nur beim ersten Start

  tags = { Name = "web" }
}

# Datenbankserver (Platzhalter, die Datenbank kommt in KN06)
resource "aws_instance" "intern" {
  ami                         = local.ami_ubuntu
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.kn04.id
  private_ip                  = local.ip_intern
  vpc_security_group_ids      = [aws_security_group.intern.id]
  user_data                   = file("cloud-init-template.yaml") # unverändertes Template
  user_data_replace_on_change = true

  tags = { Name = "intern" }
}

# Statische öffentliche IP für den Webserver
resource "aws_eip" "web" {
  instance = aws_instance.web.id
  tags     = { Name = "IP-Web-${local.gruppe}" }
}

output "elastic_ip_web" {
  value = aws_eip.web.public_ip
}

output "private_ip_web" {
  value = aws_instance.web.private_ip
}

output "private_ip_intern" {
  value = aws_instance.intern.private_ip
}
