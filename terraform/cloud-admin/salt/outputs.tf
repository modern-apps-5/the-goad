output "salt_url" {
  description = "The Salt UI. Log in as root with salt_root_password."
  value       = "https://${var.salt_hostname}"
}

output "salt_master" {
  description = "What a minion's master setting names: the Salt master on 4505 and 4506."
  value       = var.salt_hostname
}

output "salt_address" {
  description = "The load balancer's address, which the DNS record points at."
  value       = local.salt_address
}

output "salt_root_password" {
  description = "Password of the Salt UI's root user. terraform output -raw salt_root_password"
  value       = random_password.raas_root.result
  sensitive   = true
}
