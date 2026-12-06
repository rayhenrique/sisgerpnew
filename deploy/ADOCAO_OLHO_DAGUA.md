# Adoção dos comandos em Olho d’Água

A instância já está preparada. Preserve `sisgerp.service`, `instance.conf`, o drop-in, o sudoers, o ambiente, os releases e a configuração CloudPanel/Nginx. Use o checkout de preparação existente, separado do checkout gerenciado. Execute como `sisgerp-olhodagua` depois que a entrega aprovada estiver disponível na `main`.

Confira `stat -c '%a %n' "$HOME"`. Se o CloudPanel deixou o HOME com modo `770`, execute `chmod go-w -- "$HOME"` como usuário dedicado e confira `750`. Confira também o primeiro perfil presente na ordem `.bash_profile`, `.bash_login`, `.profile`. Se o arquivo regular e de sua propriedade estiver gravável por grupo ou outros, execute `chmod go-w` no arquivo apontado.

```bash
cd "$HOME/sisgerp-adocao"
git pull --ff-only --no-tags origin main
git rev-parse HEAD
# Compare com o SHA aprovado antes de continuar.
bash scripts/install-vps-commands.sh
"$HOME/.local/bin/sisgerp-status"
```

Mesmo se os comandos da 1.0.6 já estiverem instalados, execute o instalador da 1.0.7 uma vez para gravar o PATH no perfil Bash. Abra uma nova sessão SSH e execute `command -v sisgerp-status` e `sisgerp-status`.

Confira se o status mostra `sisgerp.service`, a versão e o SHA antes registrados e o healthcheck saudável. Os atalhos ficam em `~/.local/bin`. Use [Atualização](ATUALIZACAO.md) apenas na janela autorizada, com o projeto Supabase e o SHA revisados. O [guia de segurança 1.0.5](SEGURANCA_1_0_5.md) mantém o procedimento da migration dessa versão.
