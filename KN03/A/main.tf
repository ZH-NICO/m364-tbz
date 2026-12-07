# Welche Provider (Plugins) OpenTofu braucht
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws" # Provider für AWS
      version = "~> 6.0"        # nur Version 6.x, damit nichts plötzlich bricht
    }
  }
}

# Verbindung zu AWS, das Learner Lab läuft in us-east-1
provider "aws" {
  region = "us-east-1"
}

# Security Group = Firewall für die Instanz
resource "aws_security_group" "kn03" {
  name        = "KN03-SG-Nico"             # Name in AWS
  description = "SSH und HTTP fuer KN03"   # Beschreibung (keine Umlaute erlaubt)

  # eingehend: SSH (Port 22) von überall
  ingress {
    description = "SSH Zugang"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # eingehend: HTTP (Port 80) von überall
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "KN03-SG-Nico" # Name, den man in der Konsole sieht
  }
}
