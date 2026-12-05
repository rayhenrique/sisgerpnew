# CloudPanel e SISGERP

Mantenha DNS, TLS e o proxy no CloudPanel. Para instalações novas, configure o upstream em `http://127.0.0.1:PORTA` e use o Systemd para iniciar a aplicação. O [procedimento operacional](CLOUDPANEL_DEPLOY_TERMINAL.md) cobre instalação, atualização, status e rollback.

O diretório público do site deve ficar separado do diretório gerenciado pelo SISGERP. Preserve as regras do proxy existente. O [modelo Nginx](nginx.sisgerp.conf) serve para configuração independente do CloudPanel, com domínio e porta substituídos antes da revisão.
