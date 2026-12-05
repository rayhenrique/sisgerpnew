# Adoção dos comandos em Olho d’Água

A instância já está preparada. Preserve `sisgerp.service`, `instance.conf`, o drop-in, o sudoers, o ambiente, os releases e a configuração CloudPanel/Nginx. Use o checkout de preparação existente, separado do checkout gerenciado. Execute como `sisgerp-olhodagua` depois que a entrega aprovada estiver disponível na `main`.

```bash
cd "$HOME/sisgerp-adocao"
git pull --ff-only --no-tags origin main
git rev-parse HEAD
# Compare com o SHA aprovado antes de continuar.
bash scripts/install-vps-commands.sh
export PATH="$HOME/.local/bin:$PATH"
sisgerp-status
```

Confira se o status mostra `sisgerp.service`, a versão e o SHA antes registrados e o healthcheck saudável. Os atalhos ficam em `~/.local/bin`. Use [Atualização](ATUALIZACAO.md) apenas na janela autorizada, com o projeto Supabase e o SHA revisados. O [guia de segurança 1.0.5](SEGURANCA_1_0_5.md) mantém o procedimento da migration dessa versão.
