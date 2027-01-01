<div align="right">
  <a href="#english">🇺🇸 English</a> &nbsp;|&nbsp;
  <a href="#português">🇧🇷 Português</a>
</div>

# SSH User Setup

---

## English

### create-ssh-user

Bash script that creates a Linux user with an SSH key pair ready for automation (N8N, CI/CD, deploy, etc.).

The private key is generated in a temporary directory (in memory, `/dev/shm`, when available), displayed once and removed when the script exits. It is never saved in the user's home.

---

#### Prerequisites

- Linux server. Tested on Debian 10, 11, 12 and Ubuntu 18.04, 20.04, 24.04 (OpenSSH 7.6 to 9.6)
- Must be run as **root** or with `sudo`
- `useradd` and `ssh-keygen` (`openssh-client`); `sudo` and `visudo` only when the user gets sudo access
- `setsid` (util-linux) when a passphrase is used

The username must use lowercase letters, digits, `_` or `-` (up to 32 characters, not starting with a digit or `-`). Dots are rejected because sudo ignores such files in `/etc/sudoers.d`.

The script stops without changing anything if the user, the group, the home directory or a sudo rule for that name already exists. If a later step fails, it removes the user, home and sudo rule it had created (parent directories of a custom `--home-dir` are kept). With `--no-sudo`, it also aborts if an existing rule (group, list or alias) would give the new user sudo, including a rule that applies to every user. Keys shipped in `/etc/skel/.ssh/authorized_keys` are kept, and the script reports how many.

---

#### Installation

```bash
curl -O https://raw.githubusercontent.com/renatoanogueira/SSHUserSetup/main/create-ssh-user.sh
chmod +x create-ssh-user.sh
```

---

#### Usage

```bash
sudo ./create-ssh-user.sh [options] <username>
```

#### Options

| Option | Default | Description |
|---|---|---|
| `--no-sudo` | *(sudo enabled)* | Does not add the user to sudoers |
| `--home-dir <path>` | `/home/<username>` | Custom home directory (absolute path that does not exist yet) |
| `--comment <text>` | `<username>` | SSH key comment |
| `--passphrase <text>` | *(no passphrase)* | SSH key passphrase (visible in `ps` and shell history) |
| `--generate-passphrase` | — | Generates a random 128-bit passphrase (32 hex characters) and shows it once |
| `--copy` | — | With `--generate-passphrase`: sends it to your terminal clipboard (OSC 52) |
| `-h`, `--help` | — | Shows help |

---

#### Examples

```bash
# Basic user with sudo
sudo ./create-ssh-user.sh n8n

# User without sudo access
sudo ./create-ssh-user.sh --no-sudo deploy

# Custom home directory and key comment
sudo ./create-ssh-user.sh --home-dir /opt/n8n --comment "n8n@myserver" n8n

# Key protected with a generated passphrase, copied to your clipboard
sudo ./create-ssh-user.sh --generate-passphrase --copy deploy

# Key protected with your own passphrase
sudo ./create-ssh-user.sh --passphrase "a-long-s3cr3t" backup
```

---

#### What the script does

| Step | Action |
|---|---|
| 1 | Generates an `ed25519` SSH key pair in a temporary directory |
| 2 | Creates the Linux user with home directory and bash shell |
| 3 | Authorizes the public key in `~/.ssh/authorized_keys` |
| 4 | Adds to sudoers with no password, validated with `visudo` (unless `--no-sudo`) |
| 5 | Prints the private key to stdout |

---

#### Generated passphrase and copy

The passphrase is printed once, on its own line, after the private key. It does not appear in the arguments of `ssh-keygen`.

`--copy` uses the OSC 52 terminal sequence, so it reaches the clipboard of **your** machine through SSH. It works only if the terminal accepts it (iTerm2 needs it enabled in settings, tmux needs `set-clipboard on`, macOS Terminal.app does not support it). There is no confirmation: paste it somewhere to check. Without a terminal, the script warns and keeps the user. Enabling OSC 52 lets any program in that terminal, remote ones included, write to your clipboard, and clipboard managers may keep the passphrase in their history.

In automation, read the two blocks from the output and store them **separately**, in a secret manager. A key and its passphrase saved in the same log protect nothing.

---

#### Output example

The script messages are in Portuguese:

```
============================================
 Criar usuário SSH: n8n
============================================
  Home:       /home/n8n
  Sudo:       Sim (sem senha)
  Comentário: n8n
  Passphrase: Não
============================================

[1/5] Gerar par de chaves SSH (ed25519)...
[2/5] Criar usuário 'n8n'...
[3/5] Autorizar a chave pública...
[4/5] Adicionar ao sudoers sem senha...
[5/5] Chave privada (copie agora — não será mostrada de novo):

-------- INICIO DA CHAVE PRIVADA --------
-----BEGIN OPENSSH PRIVATE KEY-----
b3BlbnNzaC1rZXktdjEAAAA...
-----END OPENSSH PRIVATE KEY-----
--------- FIM DA CHAVE PRIVADA ----------

============================================
 Usuário 'n8n' criado com sucesso!
============================================
```

---

#### Security

- ⚠️ **Copy the private key immediately** — it cannot be recovered after the script ends
- The key is printed to stdout: do not run the script where output is logged (CI jobs, session recording)
- `--passphrase` is visible to other users in `ps` and stays in shell history
- Sudo **without password** is the default; use `--no-sudo` when the account does not need it
- To revoke sudo only:
  ```bash
  sudo rm /etc/sudoers.d/<username>
  ```
- Lost the key? Remove the user completely, then run the script again. `userdel` alone leaves the sudo rule behind:
  ```bash
  sudo rm -f /etc/sudoers.d/<username>
  sudo userdel -r <username>
  ```

---

#### Testing the connection

```bash
# Save the printed private key to a local file, then:
chmod 600 ~/.ssh/n8n_key
ssh -i ~/.ssh/n8n_key n8n@your-server-ip
```

---

#### File structure

```
create-ssh-user.sh   the script
tests/run.sh         runs the tests in containers
tests/cases.sh       test scenarios (run only inside a container)
```

---

#### Tests

Requires Docker. Runs the scenarios in disposable containers, one per tested version (`IMAGES="debian:12-slim" ./tests/run.sh` runs just one):

```bash
./tests/run.sh
```

---

#### License

[MIT](LICENSE)

---

## Português

### create-ssh-user

Script Bash que cria um usuário Linux com par de chaves SSH pronto para automação (N8N, CI/CD, deploy, etc.).

A chave privada é gerada num diretório temporário (em memória, `/dev/shm`, quando existe), exibida uma única vez e apagada quando o script termina. Ela nunca é salva no home do usuário.

---

#### Pré-requisitos

- Servidor Linux. Testado em Debian 10, 11, 12 e Ubuntu 18.04, 20.04, 24.04 (OpenSSH 7.6 a 9.6)
- Deve ser executado como **root** ou com `sudo`
- `useradd` e `ssh-keygen` (`openssh-client`); `sudo` e `visudo` só quando o usuário for ter sudo
- `setsid` (util-linux) quando houver passphrase

O username usa letras minúsculas, números, `_` ou `-` (até 32 caracteres, sem começar por número ou `-`). Ponto é recusado porque o sudo ignora arquivos com ponto em `/etc/sudoers.d`.

O script para sem alterar nada se o usuário, o grupo, o home ou uma regra de sudo com esse nome já existirem. Se um passo seguinte falhar, ele remove o usuário, o home e a regra de sudo que tinha criado (os diretórios pais de um `--home-dir` personalizado ficam). Com `--no-sudo`, ele também aborta se uma regra já existente (de grupo, em lista ou por alias) for dar sudo ao novo usuário, inclusive uma regra que valha para todos. Chaves vindas de `/etc/skel/.ssh/authorized_keys` são mantidas, e o script informa quantas.

---

#### Instalação

```bash
curl -O https://raw.githubusercontent.com/renatoanogueira/SSHUserSetup/main/create-ssh-user.sh
chmod +x create-ssh-user.sh
```

---

#### Uso

```bash
sudo ./create-ssh-user.sh [opções] <username>
```

#### Opções

| Opção | Padrão | Descrição |
|---|---|---|
| `--no-sudo` | *(sudo ativado)* | Não adiciona o usuário ao sudoers |
| `--home-dir <path>` | `/home/<username>` | Diretório home personalizado (caminho absoluto que ainda não exista) |
| `--comment <texto>` | `<username>` | Comentário da chave SSH |
| `--passphrase <texto>` | *(sem passphrase)* | Passphrase da chave SSH (visível no `ps` e no histórico) |
| `--generate-passphrase` | — | Gera uma passphrase aleatória de 128 bits (32 caracteres hex) e mostra uma vez |
| `--copy` | — | Com `--generate-passphrase`: envia para a área de transferência do seu terminal (OSC 52) |
| `-h`, `--help` | — | Exibe a ajuda |

---

#### Exemplos

```bash
# Usuário básico com sudo
sudo ./create-ssh-user.sh n8n

# Usuário sem acesso sudo
sudo ./create-ssh-user.sh --no-sudo deploy

# Diretório home personalizado e comentário da chave
sudo ./create-ssh-user.sh --home-dir /opt/n8n --comment "n8n@meuservidor" n8n

# Chave protegida com passphrase gerada e copiada
sudo ./create-ssh-user.sh --generate-passphrase --copy deploy

# Chave protegida com a sua passphrase
sudo ./create-ssh-user.sh --passphrase "s3cr3t-longa" backup
```

---

#### O que o script faz

| Passo | Ação |
|---|---|
| 1 | Gera um par de chaves SSH `ed25519` num diretório temporário |
| 2 | Cria o usuário Linux com diretório home e shell bash |
| 3 | Autoriza a chave pública em `~/.ssh/authorized_keys` |
| 4 | Adiciona ao sudoers sem senha, validado com `visudo` (salvo com `--no-sudo`) |
| 5 | Exibe a chave privada no stdout |

---

#### Passphrase gerada e cópia

A passphrase é mostrada uma única vez, sozinha numa linha, depois da chave privada. Ela não aparece nos argumentos do `ssh-keygen`.

O `--copy` usa a sequência de terminal OSC 52, então chega à área de transferência da **sua** máquina mesmo via SSH. Só funciona se o terminal aceitar (no iTerm2 é preciso habilitar, no tmux usar `set-clipboard on`, o Terminal.app do macOS não suporta). Não há confirmação: cole em algum lugar para conferir. Sem terminal, o script avisa e mantém o usuário. Habilitar OSC 52 deixa qualquer programa daquele terminal, inclusive remoto, escrever na sua área de transferência, e gerenciadores de clipboard podem guardar a passphrase no histórico.

Em automação, leia os dois blocos da saída e guarde **separados**, num cofre de segredos. Chave e passphrase gravadas no mesmo log não protegem nada.

---

#### Exemplo de saída

```
============================================
 Criar usuário SSH: n8n
============================================
  Home:       /home/n8n
  Sudo:       Sim (sem senha)
  Comentário: n8n
  Passphrase: Não
============================================

[1/5] Gerar par de chaves SSH (ed25519)...
[2/5] Criar usuário 'n8n'...
[3/5] Autorizar a chave pública...
[4/5] Adicionar ao sudoers sem senha...
[5/5] Chave privada (copie agora — não será mostrada de novo):

-------- INICIO DA CHAVE PRIVADA --------
-----BEGIN OPENSSH PRIVATE KEY-----
b3BlbnNzaC1rZXktdjEAAAA...
-----END OPENSSH PRIVATE KEY-----
--------- FIM DA CHAVE PRIVADA ----------

============================================
 Usuário 'n8n' criado com sucesso!
============================================
```

---

#### Segurança

- ⚠️ **Copie a chave privada imediatamente** — não é possível recuperá-la depois
- A chave sai no stdout: não rode onde a saída é gravada (job de CI, gravação de sessão)
- `--passphrase` fica visível para outros usuários no `ps` e no histórico do shell
- O padrão é sudo **sem senha**; use `--no-sudo` quando a conta não precisar
- Para revogar só o sudo:
  ```bash
  sudo rm /etc/sudoers.d/<username>
  ```
- Perdeu a chave? Remova o usuário por completo e rode o script de novo. O `userdel` sozinho deixa a regra de sudo para trás:
  ```bash
  sudo rm -f /etc/sudoers.d/<username>
  sudo userdel -r <username>
  ```

---

#### Testar a conexão

```bash
# Guarde a chave privada exibida num arquivo local e depois:
chmod 600 ~/.ssh/n8n_key
ssh -i ~/.ssh/n8n_key n8n@ip-do-servidor
```

---

#### Estrutura de arquivos

```
create-ssh-user.sh   o script
tests/run.sh         roda os testes em containers
tests/cases.sh       cenários de teste (só rodam dentro de um container)
```

---

#### Testes

Precisa de Docker. Roda os cenários em containers descartáveis, um por versão testada (`IMAGES="debian:12-slim" ./tests/run.sh` roda só um):

```bash
./tests/run.sh
```

---

#### Licença

[MIT](LICENSE)
