<!--
  Header for the minimal example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Minimal example

The Arc gateway alone, in its own resource group in UK South, with no machines associated. Servers
join it when they connect: pass the `gateway_id` output to `azcmagent connect --gateway-id`, the
Ansible role's `azure_arc_gateway_id` or the Puppet module's `azure_arc::gateway_id`, and allow
`endpoint_fqdn` through the firewall or proxy with the other URLs in the module README.

The environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it
with `just e2e minimal`, which applies the stack then always destroys it. Microsoft says a gateway
generally takes about 10 minutes to create, and up to 5 to delete.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
