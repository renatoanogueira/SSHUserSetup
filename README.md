<div align="right">
  <a href="#english">🇺🇸 English</a> &nbsp;|&nbsp;
  <a href="#português">🇧🇷 Português</a>
</div>

---

## English

### create-ssh-user

Bash script that creates a Linux user with an SSH key pair ready for automation (N8N, CI/CD, deploy, etc.).

The private key is displayed once and immediately deleted from disk — it never persists on the server.

---

#### Prerequisites

- Linux server (Debian, Ubuntu, or compatible)
- Must be run as **root** or with `sudo`

---

#### Installation

```bash
curl -O https://raw.githubusercontent.com/renatoanogueira/ssh-user-setup/main/create-ssh-user.sh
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
| `--home-dir <path>` | `/home/<username>` | Sets a custom home directory |
| `--comment <text>` | `<username>` | SSH key comment |
| `--passphrase <text>` | *(no passphrase)* | SSH key passphrase |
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

# Key protected with passphrase
sudo ./create-ssh-user.sh --passphrase "s3cr3t" deploy
```

---

#### What the script does

| Step | Action |
|---|---|
| 1 | Creates the Linux user with home directory and bash shell |
| 2 | Adds to sudoers with no-password (unless `--no-sudo`) |
| 3 | Generates an `ed25519` SSH key pair |
| 4 | Authorizes the public key in `~/.ssh/authorized_keys` |
| 5 | Prints the private key to stdout and **deletes it from disk** |

---

#### Output example

```
============================================
 Create SSH user: n8n
============================================
  Home:       /home/n8n
  Sudo:       Yes (no password)
  Comment:    n8n
  Passphrase: No
============================================

[1/5] Creating user 'n8n'...
[2/5] Adding to sudoers with no password...
[3/5] Generating SSH key pair (ed25519)...
[4/5] Authorizing public key on server...
[5/5] Private key (copy now — will be deleted from disk):

-------- START OF PRIVATE KEY --------
-----BEGIN OPENSSH PRIVATE KEY-----
b3BlbnNzaC1rZXktdjEAAAA...
-----END OPENSSH PRIVATE KEY-----
--------- END OF PRIVATE KEY ----------

============================================
 User 'n8n' created successfully!
============================================

  Server files:
    Public key:      /home/n8n/.ssh/n8n.pub
    Authorized keys: /home/n8n/.ssh/authorized_keys

  WARNING: The private key was shown above and deleted from disk.
```

---

#### Security

- ⚠️ **Copy the private key immediately** — it cannot be recovered after the script ends
- The private key is deleted from disk right after being displayed
- If you lose the key, delete the user and run the script again
- Users created with `--no-sudo` have no elevated privileges
- Review sudoers access after creation if not needed:
  ```bash
  sudo rm /etc/sudoers.d/<username>
  ```

---

#### Testing the connection

```bash
# Save the printed private key to a local file, then:
chmod 600 ~/.ssh/n8n_key
ssh -i ~/.ssh/n8n_key n8n@your-server-ip
```

---

## Português

### create-ssh-user

Script Bash que cria um utilizador Linux com par de chaves SSH pronto para automação (N8N, CI/CD, deploy, etc.).

A chave privada é exibida uma única vez e imediatamente apagada do disco — nunca fica armazenada no servidor.

---

#### Pré-requisitos

- Servidor Linux (Debian, Ubuntu ou compatível)
- Deve ser executado como **root** ou com `sudo`

---

#### Instalação

```bash
curl -O https://raw.githubusercontent.com/renatoanogueira/ssh-user-setup/main/create-ssh-user.sh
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
| `--no-sudo` | *(sudo ativado)* | Não adiciona o utilizador ao sudoers |
| `--home-dir <path>` | `/home/<username>` | Define um diretório home personalizado |
| `--comment <texto>` | `<username>` | Comentário da chave SSH |
| `--passphrase <texto>` | *(sem passphrase)* | Passphrase da chave SSH |
| `-h`, `--help` | — | Exibe a ajuda |

---

#### Exemplos

```bash
# Utilizador básico com sudo
sudo ./create-ssh-user.sh n8n

# Utilizador sem acesso sudo
sudo ./create-ssh-user.sh --no-sudo deploy

# Diretório home personalizado e comentário da chave
sudo ./create-ssh-user.sh --home-dir /opt/n8n --comment "n8n@meuservidor" n8n

# Chave protegida com passphrase
sudo ./create-ssh-user.sh --passphrase "s3cr3t" deploy
```

---

#### O que o script faz

| Passo | Ação |
|---|---|
| 1 | Cria o utilizador Linux com diretório home e shell bash |
| 2 | Adiciona ao sudoers sem password (salvo se `--no-sudo`) |
| 3 | Gera um par de chaves SSH `ed25519` |
| 4 | Autoriza a chave pública em `~/.ssh/authorized_keys` |
| 5 | Exibe a chave privada no stdout e **apaga-a do disco** |

---

#### Exemplo de output

```
============================================
 Criar utilizador SSH: n8n
============================================
  Home:       /home/n8n
  Sudo:       Sim (sem password)
  Comentario: n8n
  Passphrase: Não
============================================

[1/5] Criar utilizador 'n8n'...
[2/5] Adicionar ao sudoers sem password...
[3/5] Gerar par de chaves SSH (ed25519)...
[4/5] Autorizar chave publica no servidor...
[5/5] Chave privada (copiar agora — sera apagada do disco):

-------- INICIO DA CHAVE PRIVADA --------
-----BEGIN OPENSSH PRIVATE KEY-----
b3BlbnNzaC1rZXktdjEAAAA...
-----END OPENSSH PRIVATE KEY-----
--------- FIM DA CHAVE PRIVADA ----------

============================================
 Utilizador 'n8n' criado com sucesso!
============================================

  Ficheiros no servidor:
    Chave publica:   /home/n8n/.ssh/n8n.pub
    Authorized keys: /home/n8n/.ssh/authorized_keys

  ATENCAO: A chave privada foi exibida acima e apagada do disco.
```

---

#### Segurança

- ⚠️ **Copie a chave privada imediatamente** — não é possível recuperá-la após o script terminar
- A chave privada é apagada do disco logo após ser exibida
- Se perder a chave, apague o utilizador e execute o script novamente
- Utilizadores criados com `--no-sudo` não têm privilégios elevados
- Revogue o acesso sudo após a criação se não for necessário:
  ```bash
  sudo rm /etc/sudoers.d/<username>
  ```

---

#### Testar a ligação

```bash
# Guarde a chave privada exibida num ficheiro local e depois:
chmod 600 ~/.ssh/n8n_key
ssh -i ~/.ssh/n8n_key n8n@ip-do-servidor
```
