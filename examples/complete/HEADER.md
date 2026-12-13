<!--
  Header for the complete example README. Edit this file, then run `just docs`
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

# Complete example

One baseline across the subscription the providers sign in to and any in
`additional_subscription_ids`: Defender CSPM, Defender for Servers Plan 2 (Plan 1 in the
subscriptions listed in `servers_plan_1_subscription_ids`), Defender for Storage with malware
scanning capped at 5,000 GB a month per account, Key Vault and Resource Manager, the security
contact, the Defender for Endpoint and Defender for Cloud Apps integrations, a custom workspace
(created here with the libre-devops resource group and workspace modules) and the vulnerability
assessment provider.

**This turns on paid Defender plans in every subscription listed.** Read the module README's Cost
section first. `just e2e complete` applies then always destroys, which puts every plan back to Free,
and needs `DEFENDER_ACCEPT_BILLING=yes`.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
