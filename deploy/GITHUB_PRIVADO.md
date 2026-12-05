# Usar repositório privado com Deploy Key

O HTTPS atual continua funcionando para o repositório público. Na migração, use uma Deploy Key SSH **somente leitura por usuário dedicado**.

1. Como usuário dedicado, gere um par dedicado com `ssh-keygen -t ed25519 -f "$HOME/.ssh/sisgerp_deploy"`. Proteja `~/.ssh` com modo 700 e a chave privada com modo 600. Cadastre somente a chave pública no repositório e deixe a permissão de escrita desmarcada.
2. Verifique o fingerprint do host GitHub em fonte oficial antes de aceitar a chave do host. Em `~/.ssh/config`, defina um alias como `github-sisgerp`, com `HostName github.com`, `User git`, `IdentityFile ~/.ssh/sisgerp_deploy` e `IdentitiesOnly yes`. Confirme leitura por `git ls-remote git@github-sisgerp:ORG/REPO.git refs/heads/main`.
3. Fora da janela de atualização, altere `REPO_URL` no `instance.conf` e os remotos `origin` do checkout de preparação e de `APP_DIR/repo` para a mesma URL SSH. Execute a operação como usuário dedicado. A configuração do Systemd e do CloudPanel permanece na instância.

[Deploy Keys no GitHub](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/managing-deploy-keys)
