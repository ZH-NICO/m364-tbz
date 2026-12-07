# Korrigierte Version von review-config.tf (KN03, Teil D)

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0" # Version festlegen, damit ein neues Major-Release nichts kaputt macht
    }
  }
}

# Keine Zugangsdaten im Code! OpenTofu liest sie aus ~/.aws/credentials
# (Credentials-Routine aus dem Learner Lab). Region: das Learner Lab erlaubt nur us-east-1.
provider "aws" {
  region = "us-east-1"
}

# Eigene öffentliche IP, nur von dort darf man per SSH rein.
# Aufruf z. B.: tofu plan -var "my_ip=203.0.113.10/32"
variable "my_ip" {
  description = "Eigene IP im CIDR-Format, z. B. 203.0.113.10/32"
  type        = string
}

resource "aws_security_group" "db_sg" {
  name        = "database-security-group"
  description = "Security group for the database server"

  # Datenbank nur für Server in derselben Security Group (z. B. den App-Server),
  # nicht für das ganze Internet
  ingress {
    description = "MariaDB nur intern"
    from_port   = 3306
    to_port     = 3306
    protocol    = "tcp"
    self        = true
  }

  # SSH nur von meiner eigenen IP
  ingress {
    description = "SSH nur von meiner IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "database-security-group"
  }
}

resource "aws_instance" "database" {
  ami                    = "ami-0389f259f4c545f2e" # Ubuntu Server 26.04 in us-east-1 (AMI-IDs gelten nur pro Region)
  instance_type          = "t3.micro"              # Standard im Modul, neuere Generation als t2
  vpc_security_group_ids = [aws_security_group.db_sg.id]

  # Ohne Key oder cloud-init kommt niemand auf den Server, und es ist keine Datenbank installiert
  user_data = file("cloud-init-db.yaml")
  user_data_replace_on_change = true

  tags = {
    Name = "database-server"
  }
}

output "private_ip" {
  value = aws_instance.database.private_ip # die DB wird intern angesprochen, nicht über eine öffentliche IP
}
