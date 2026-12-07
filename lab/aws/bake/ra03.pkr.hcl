# AMI for every host of the RA-03 cell (blueprint §3.5): container engine,
# compose plugin, the service images pinned by digest, the RA-03 build and
# harness, pytest for the runner, and a firewall tool for L-2.
#
# Runs in the account's default VPC with a temporary public IP, because baking
# needs the internet and cells never have it. Nothing baked here holds a lab
# secret: secrets arrive per zone at boot (cells/ra03, lab_secrets).
#
#   packer init ra03.pkr.hcl
#   packer build -var-file=ra03.pkrvars.hcl ra03.pkr.hcl

packer {
  required_version = ">= 1.11.0"
  required_plugins {
    amazon = {
      source  = "github.com/hashicorp/amazon"
      version = "~> 1.3"
    }
  }
}

variable "region" { type = string }
variable "source_ami" {
  type        = string
  description = "Pinned AL2023 x86_64 AMI ID. Record it in the build record."
}
variable "build_record" {
  type        = string
  description = "e.g. BR-RA03-0.1"
}
variable "compose_version" {
  type        = string
  description = "Docker Compose plugin release, e.g. v2.40.3. Record it in the build record."
}
variable "instance_type" {
  type    = string
  default = "m7i.large"
}
variable "expires" {
  type        = string
  description = "RFC 3339 time after which the reaper may stop the bake instance if it is left behind."
}

locals {
  repo_lab = "${path.root}/../../ra03"
}

source "amazon-ebs" "ra03" {
  region                      = var.region
  source_ami                  = var.source_ami
  instance_type               = var.instance_type
  ssh_username                = "ec2-user"
  associate_public_ip_address = true
  ami_name                    = "tml-${lower(var.build_record)}-{{timestamp}}"
  ami_description             = "TML lab, ${var.build_record}"
  encrypt_boot                = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  run_tags = {
    "tml:cell"    = "bake"
    "tml:arm"     = "none"
    "tml:expires" = var.expires
    "tml:owner"   = "tml-lab"
  }
  tags = {
    "tml:cell"         = "bake"
    "tml:build-record" = var.build_record
    "tml:owner"        = "tml-lab"
  }
}

build {
  sources = ["source.amazon-ebs.ra03"]

  provisioner "shell" {
    inline = [
      "set -eux",
      "sudo dnf -y install docker python3-pip nftables",
      "sudo systemctl enable docker",
      "sudo systemctl start docker",
      "sudo mkdir -p /usr/local/lib/docker/cli-plugins /opt/tml/lab",
      "arch=$(uname -m)",
      "base=https://github.com/docker/compose/releases/download/${var.compose_version}",
      "curl -fsSLo /tmp/docker-compose \"$base/docker-compose-linux-$arch\"",
      "curl -fsSLo /tmp/docker-compose.sha256 \"$base/docker-compose-linux-$arch.sha256\"",
      "(cd /tmp && sed 's# \\*\\?docker-compose-linux-.*# docker-compose#' docker-compose.sha256 | sha256sum -c -)",
      "sudo install -m 0755 /tmp/docker-compose /usr/local/lib/docker/cli-plugins/docker-compose",
      "sudo docker compose version",
    ]
  }

  provisioner "file" {
    source      = local.repo_lab
    destination = "/tmp/ra03"
  }

  provisioner "shell" {
    inline = [
      "set -eux",
      "sudo mv /tmp/ra03 /opt/tml/lab/ra03",
      "sudo rm -f /opt/tml/lab/ra03/compose/env/secrets.env",
      "sudo rm -rf /opt/tml/lab/ra03/results",
      "cd /opt/tml/lab/ra03",
      "set -a; . compose/env/images.env; set +a",
      "for img in \"$PYTHON_IMAGE\" \"$SPICEDB_IMAGE\" \"$QDRANT_IMAGE\"; do sudo docker pull \"$img\"; done",
      "sudo docker build --build-arg PYTHON_IMAGE=\"$PYTHON_IMAGE\" --build-arg CORPUS_SEED=1 -t tml-ra03:dev .",
      "sudo python3 -m pip install --require-hashes -r harness/requirements.txt",
      "python3 -m pytest --version",
      "sudo docker image ls --digests | sudo tee /opt/tml/image-manifest.txt",
      "sha256sum $(find /opt/tml/lab/ra03 -type f | sort) | sudo tee /opt/tml/lab-files.sha256 >/dev/null",
    ]
  }

  post-processor "manifest" {
    output = "bake-manifest.json"
  }
}
