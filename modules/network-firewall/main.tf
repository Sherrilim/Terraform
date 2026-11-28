locals {
  ports = sort([for port in var.allowed_tcp_ports : tostring(port)])
  # L4 starter policy; no TLS decryption or threat-signature inspection.
  rules = join("\n", [for i, port in local.ports :
    "pass tcp any any -> any ${port} (msg:\"Allow TCP ${port}\"; sid:${1000 + i}; rev:1;)"
  ])
}

resource "aws_networkfirewall_rule_group" "web" {
  name     = "${var.name}-tcp-allow"
  capacity = 100
  type     = "STATEFUL"
  rule_group {
    rules_source {
      rules_string = local.rules
    }
    stateful_rule_options {
      rule_order = "STRICT_ORDER"
    }
  }
}

resource "aws_networkfirewall_firewall_policy" "this" {
  name = "${var.name}-policy"
  firewall_policy {
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]
    stateful_default_actions           = ["aws:drop_established", "aws:alert_established"]
    stateful_engine_options {
      rule_order = "STRICT_ORDER"
    }
    stateful_rule_group_reference {
      resource_arn = aws_networkfirewall_rule_group.web.arn
      priority     = 100
    }
  }
}

resource "aws_networkfirewall_firewall" "this" {
  name                = "${var.name}-firewall"
  vpc_id              = var.vpc_id
  firewall_policy_arn = aws_networkfirewall_firewall_policy.this.arn
  dynamic "subnet_mapping" {
    for_each = var.subnet_ids
    content {
      subnet_id = subnet_mapping.value
    }
  }
}

resource "aws_cloudwatch_log_group" "firewall" {
  for_each          = toset(["FLOW", "ALERT"])
  name              = "/aws/network-firewall/${var.name}/${lower(each.key)}"
  retention_in_days = var.log_retention_days
}

resource "aws_networkfirewall_logging_configuration" "this" {
  firewall_arn = aws_networkfirewall_firewall.this.arn
  logging_configuration {
    dynamic "log_destination_config" {
      for_each = aws_cloudwatch_log_group.firewall
      content {
        log_destination = {
          logGroup = log_destination_config.value.name
        }
        log_destination_type = "CloudWatchLogs"
        log_type             = log_destination_config.key
      }
    }
  }
}
