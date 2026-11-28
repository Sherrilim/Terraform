output "firewall_arn" {
  value = aws_networkfirewall_firewall.this.arn
}

output "endpoint_ids" {
  value = { for sync in aws_networkfirewall_firewall.this.firewall_status[0].sync_states : sync.availability_zone => sync.attachment[0].endpoint_id }
}
