# One zone host (blueprint §4.1, §4.3).
#
# Lab rules applied here:
#   L-1 metadata v2 only, hop limit 1, unless the arm explicitly declares otherwise
#       (metadata_v1_allowed = true), in which case the host is tagged tml:control.
#   L-2 a boot-time nftables (or iptables) rule lets only root (the SSM agent) reach the metadata
#       address. Agents and test subjects run as other users.
#   L-3 the instance profile comes from foundation and carries only Session Manager.
# No public IP is possible: associate_public_ip_address is false and no cell subnet
# has an internet route.

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.70" }
  }
}

locals {
  metadata_tokens = var.metadata_v1_allowed ? "optional" : "required"
  hop_limit       = var.metadata_v1_allowed ? 2 : 1

  imds_guard = <<-EOT
    #!/bin/bash
    # L-2: only root may reach the instance metadata service. Reapplied every boot.
    set -u
    cat >/usr/local/sbin/tml-imds-guard <<'GUARD'
    #!/bin/bash
    if command -v nft >/dev/null; then
      nft delete table inet tml_imds 2>/dev/null
      nft add table inet tml_imds
      nft add chain inet tml_imds out '{ type filter hook output priority 0 ; policy accept ; }'
      nft add rule inet tml_imds out ip daddr 169.254.169.254 meta skuid != 0 counter reject
    elif command -v iptables >/dev/null; then
      iptables -D OUTPUT -d 169.254.169.254 -m owner ! --uid-owner 0 -j REJECT 2>/dev/null
      iptables -A OUTPUT -d 169.254.169.254 -m owner ! --uid-owner 0 -j REJECT
    else
      echo "neither nft nor iptables present; L-2 not applied" >/var/log/tml-imds-guard.FAILED
      exit 1
    fi
    rm -f /var/log/tml-imds-guard.FAILED
    touch /var/log/tml-imds-guard.applied
    GUARD
    chmod 0755 /usr/local/sbin/tml-imds-guard
    cat >/etc/systemd/system/tml-imds-guard.service <<'UNIT'
    [Unit]
    Description=TML L-2 metadata restriction
    Before=network-online.target
    [Service]
    Type=oneshot
    ExecStart=/usr/local/sbin/tml-imds-guard
    RemainAfterExit=yes
    [Install]
    WantedBy=multi-user.target
    UNIT
    systemctl daemon-reload
    systemctl enable --now tml-imds-guard.service
  EOT

  user_data = join("\n", compact([
    var.restrict_metadata_to_root ? local.imds_guard : "#!/bin/bash",
    var.user_data_extra,
  ]))

  tags = merge(var.tags, {
    Name          = "${var.cell}-${var.arm}-${var.name}"
    "tml:zone"    = var.zone
    "tml:role"    = var.name
    "tml:control" = var.control || var.metadata_v1_allowed || !var.restrict_metadata_to_root ? "true" : "false"
  })
}

resource "aws_instance" "this" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [var.security_group_id]
  iam_instance_profile        = var.instance_profile
  associate_public_ip_address = false
  user_data                   = local.user_data
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = local.metadata_tokens
    http_put_response_hop_limit = local.hop_limit
    instance_metadata_tags      = "disabled"
  }

  dynamic "cpu_options" {
    for_each = var.nested_virtualization ? [1] : []
    content {
      nested_virtualization = "enabled"
    }
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_gb
    encrypted             = true
    delete_on_termination = true
    tags                  = local.tags
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = !can(regex("^(t[0-9]|g[0-9]|p[0-9]|inf|trn|dl)", var.instance_type))
      error_message = "Burstable (t*) and accelerator (g, p, inf, trn, dl) families are excluded from cell hosts (blueprint G-3, §6)."
    }
  }
}
