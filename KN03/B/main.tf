# Welche Provider (Plugins) OpenTofu braucht
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws" # Provider für AWS
      version = "~> 6.0"        # nur Version 6.x
    }
  }
}

# Verbindung zu AWS, das Learner Lab läuft in us-east-1
provider "aws" {
  region = "us-east-1"
}

# Firewall für die Instanz
resource "aws_security_group" "web" {
  name        = "KN03-SG-Nico"
  description = "SSH und HTTP fuer KN03"

  # eingehend: SSH von überall
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # eingehend: HTTP von überall
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # ausgehend: alles erlaubt (z. B. für apt update)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1" # -1 = alle Protokolle
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "KN03-SG-Nico"
  }
}

# Die virtuelle Maschine
resource "aws_instance" "web" {
  ami           = "ami-0389f259f4c545f2e" # Ubuntu Server 26.04 (us-east-1, 05.12.2026)
  instance_type = "t3.micro"              # 2 vCPU, 1 GiB RAM

  # Verweis auf die Security Group oben -> OpenTofu erstellt zuerst die SG
  vpc_security_group_ids = [aws_security_group.web.id]

  # cloud-init aus KN02, kein Key Pair im GUI nötig (Keys stehen in der Datei)
  user_data = file("cloud-init-template.yaml")

  # cloud-init läuft nur beim ersten Start -> bei Änderung neue Instanz bauen
  user_data_replace_on_change = true

  tags = {
    Name = "KN03-Nico-Web"
  }
}

# Gibt nach dem apply die öffentliche IP aus
output "public_ip" {
  value = aws_instance.web.public_ip
}
