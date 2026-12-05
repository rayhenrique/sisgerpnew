"""Drive the installer on a Linux pseudo-terminal with disposable inputs."""
import errno
import os
import pty
import select
import sys
import termios
import time

mode, script, district, domain, user, group, port = sys.argv[1:]
secrets = ("fixtureAnonSensitive", "fixtureServiceSensitive")
prompts = []
if mode in ("new", "dry", "port", "fail", "dir"):
    prompts.extend([
        ("Identificador do município", district, False),
        ("Usuário Linux dedicado", user, False),
        ("Grupo Linux primário", group, False),
        ("Domínio CloudPanel", domain, False),
        ("Porta interna loopback", port, False),
        ("Quantidade de releases", "", False),
        ("Remoto Git", "https://example.org/project.git", False),
    ])
if mode in ("new", "fail", "resume"):
    prompts.append(("Digite PREPARAR", "PREPARAR " + district, False))
if mode in ("new", "fail"):
    prompts.extend([
        ("URL HTTPS do projeto Supabase", "https://" + district + ".supabase.co", False),
        ("Chave pública Supabase", secrets[0], True),
        ("Chave Supabase service_role", secrets[1], True),
        ("Habilitar Painel do Gestor", "", False),
        ("Habilitar backup", "", False),
    ])

pid, fd = pty.fork()
if pid == 0:
    args = ["bash", script]
    if mode == "dry":
        args.append("--dry-run")
    os.execvp("bash", args)

output = bytearray()
deadline = time.monotonic() + 25
cursor = 0
try:
    while time.monotonic() < deadline:
        if not select.select([fd], [], [], 0.25)[0]:
            continue
        try:
            chunk = os.read(fd, 65536)
        except OSError as error:
            if error.errno == errno.EIO:
                break
            raise
        if not chunk:
            break
        output.extend(chunk)
        if not prompts:
            continue
        cue, answer, hidden = prompts[0]
        start = output.find(cue.encode(), cursor)
        if start >= 0 and b": " in output[start:]:
            if hidden:
                for _ in range(100):
                    if not termios.tcgetattr(fd)[3] & termios.ECHO:
                        break
                    time.sleep(0.01)
                else:
                    raise AssertionError("Prompt de segredo manteve eco")
            os.write(fd, (answer + "\n").encode())
            cursor = len(output)
            prompts.pop(0)
    else:
        os.kill(pid, 9)
        raise AssertionError("Instalador excedeu o tempo do teste")

    _, status = os.waitpid(pid, 0)
    for secret in secrets:
        assert secret.encode() not in output, "Segredo apareceu no terminal"
    print(output.decode(errors="replace"), end="")
    if mode in ("new", "resume", "dry"):
        assert os.waitstatus_to_exitcode(status) == 0 and not prompts
    else:
        assert os.waitstatus_to_exitcode(status) != 0
finally:
    os.close(fd)
