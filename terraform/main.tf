provider "aws" {
  region = var.region
}

################################################
# VPC
################################################

resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name = "fullstack-vpc"
  }
}

################################################
# Public Subnet
################################################

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "ap-south-1a"
  map_public_ip_on_launch = true

  tags = {
    Name = "public-subnet"
  }
}

################################################
# Internet Gateway
################################################

resource "aws_internet_gateway" "gw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "fullstack-igw"
  }
}

################################################
# Route Table
################################################

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.gw.id
  }

  tags = {
    Name = "public-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

################################################
# Security Group
################################################

resource "aws_security_group" "app_sg" {
  name        = "fullstack-sg"
  description = "Allow SSH Flask Express"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Flask"
    from_port   = 5000
    to_port     = 5000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Express"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Internal Communication"
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    self        = true
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

################################################
# Ubuntu AMI
################################################

data "aws_ami" "ubuntu" {
  most_recent = true

  owners = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }
}

################################################
# Backend EC2 - Flask
################################################

resource "aws_instance" "backend" {

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.app_sg.id]
  key_name               = var.key_name

  user_data = <<-EOF
#!/bin/bash

apt-get update -y
apt-get install -y python3 python3-pip

mkdir -p /app

cat > /app/app.py << 'PYTHON'
from flask import Flask

app = Flask(__name__)

@app.route("/")
def home():
    return "Flask Backend Running Successfully"

app.run(host="0.0.0.0", port=5000)
PYTHON

pip3 install flask

nohup python3 /app/app.py > /var/log/flask.log 2>&1 &
EOF

  tags = {
    Name = "Backend-Server"
  }
}

################################################
# Frontend EC2 - Express
################################################

resource "aws_instance" "frontend" {

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.app_sg.id]
  key_name               = var.key_name

  user_data = <<-EOF
#!/bin/bash

apt-get update -y
apt-get install -y nodejs npm

mkdir -p /app

cat > /app/server.js << 'NODE'
const express = require("express");

const app = express();

app.get("/", (req, res) => {
    res.send("Express Frontend Running Successfully");
});

app.listen(3000, "0.0.0.0", () => {
    console.log("Server running on port 3000");
});
NODE

cd /app

npm init -y
npm install express

nohup node server.js > /var/log/express.log 2>&1 &
EOF

  tags = {
    Name = "Frontend-Server"
  }
}

################################################
# Outputs
################################################

output "backend_public_ip" {
  value = aws_instance.backend.public_ip
}

output "frontend_public_ip" {
  value = aws_instance.frontend.public_ip
}

output "backend_url" {
  value = "http://${aws_instance.backend.public_ip}:5000"
}

output "frontend_url" {
  value = "http://${aws_instance.frontend.public_ip}:3000"
}