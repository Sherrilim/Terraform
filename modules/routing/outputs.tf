output "app_route_table_ids" {
  value = { for az in keys(var.subnets) : az => aws_route_table.subnet["${az}/app"].id }
}

output "igw_route_table_id" {
  value = aws_route_table.igw.id
}

output "subnet_route_table_ids" {
  value = { for key, rt in aws_route_table.subnet : key => rt.id }
}
