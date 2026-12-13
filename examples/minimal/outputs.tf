output "endpoint_fqdn" {
  description = "The gateway's host name, to allow through the firewall or proxy."
  value       = module.arc_gateway.endpoint_fqdn
}

output "gateway_id" {
  description = "Resource id of the Arc gateway, for azcmagent connect --gateway-id."
  value       = module.arc_gateway.id
}
