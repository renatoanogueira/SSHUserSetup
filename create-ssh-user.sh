#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# create-ssh-user.sh
# Cria um utilizador Linux com par de chaves SSH.
# ---------------------------------------------------------------------------

SCRIPT_NAME="$(basename "$0")"
SUDO_ENABLED=true
HOME_BASE=""
KEY_COMMENT=""
KEY_PASSPHRASE=""

usage() {
    cat <<EOF
Uso: $SCRIPT_NAME [opcoes] <username>

Cria um utilizador com par de chaves SSH pronto para automacao (N8N, CI/CD, etc).

Parametros:
  <username>              Nome do utilizador a criar (obrigatorio)

Opcoes:
  -h, --help                  Mostra esta ajuda
  --no-sudo                   Nao adiciona o utilizador ao sudoers
  --home-dir <path>           Define o diretorio home (default: /home/<username>)
  --comment <text>            Comentario da chave SSH (default: <username>)
  --passphrase <passphrase>   Passphrase da chave SSH (default: sem passphrase)

Exemplos:
  $SCRIPT_NAME n8n
  $SCRIPT_NAME --no-sudo deploy
  $SCRIPT_NAME --home-dir /opt/n8n --comment "n8n@89creative" n8n
  $SCRIPT_NAME --passphrase "s3cr3t" deploy
EOF
    exit 0
}

# ---------------------------------------------------------------------------
# Parse argumentos
# ---------------------------------------------------------------------------
USERNAME=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            usage
            ;;
        --no-sudo)
            SUDO_ENABLED=false
            shift
            ;;
        --home-dir)
            [[ -z "${2:-}" ]] && { echo "Erro: --home-dir requer um caminho."; exit 1; }
            HOME_BASE="$2"
            shift 2
            ;;
        --comment)
            [[ -z "${2:-}" ]] && { echo "Erro: --comment requer um valor."; exit 1; }
            KEY_COMMENT="$2"
            shift 2
            ;;
        --passphrase)
            [[ -z "${2:-}" ]] && { echo "Erro: --passphrase requer um valor."; exit 1; }
            KEY_PASSPHRASE="$2"
            shift 2
            ;;
        -*)
            echo "Erro: opcao desconhecida '$1'"
            echo "Usa '$SCRIPT_NAME --help' para ver as opcoes disponiveis."
            exit 1
            ;;
        *)
            [[ -n "$USERNAME" ]] && { echo "Erro: so podes indicar um username."; exit 1; }
            USERNAME="$1"
            shift
            ;;
    esac
done

if [[ -z "$USERNAME" ]]; then
    echo "Erro: o username e obrigatorio."
    echo "Usa '$SCRIPT_NAME --help' para ver as opcoes disponiveis."
    exit 1
fi

# Verificar se esta a correr como root
if [[ "$(id -u)" -ne 0 ]]; then
    echo "Erro: este script precisa de ser executado como root (ou com sudo)."
    exit 1
fi

# ---------------------------------------------------------------------------
# Defaults
# ---------------------------------------------------------------------------
USER_HOME="${HOME_BASE:-/home/$USERNAME}"
KEY_COMMENT="${KEY_COMMENT:-${USERNAME}}"
SSH_DIR="$USER_HOME/.ssh"
KEY_PATH="$SSH_DIR/$USERNAME"

# ---------------------------------------------------------------------------
# Verificar se o utilizador ja existe
# ---------------------------------------------------------------------------
if id "$USERNAME" &>/dev/null; then
    echo "Erro: o utilizador '$USERNAME' ja existe."
    exit 1
fi

echo "============================================"
echo " Criar utilizador SSH: $USERNAME"
echo "============================================"
echo "  Home:       $USER_HOME"
echo "  Sudo:       $( $SUDO_ENABLED && echo 'Sim (sem password)' || echo 'Nao' )"
echo "  Comentario: $KEY_COMMENT"
echo "  Passphrase: $( [[ -n "$KEY_PASSPHRASE" ]] && echo 'Sim' || echo 'Nao' )"
echo "============================================"
echo ""

# ---------------------------------------------------------------------------
# 1. Criar utilizador
# ---------------------------------------------------------------------------
echo "[1/5] Criar utilizador '$USERNAME'..."
if [[ "$USER_HOME" == "/home/$USERNAME" ]]; then
    useradd -m -s /bin/bash "$USERNAME"
else
    useradd -m -d "$USER_HOME" -s /bin/bash "$USERNAME"
fi

# ---------------------------------------------------------------------------
# 2. Sudoers (se ativado)
# ---------------------------------------------------------------------------
if $SUDO_ENABLED; then
    echo "[2/5] Adicionar ao sudoers sem password..."
    echo "$USERNAME ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/$USERNAME"
    chmod 440 "/etc/sudoers.d/$USERNAME"
else
    echo "[2/5] Sudo desativado — a saltar..."
fi

# ---------------------------------------------------------------------------
# 3. Gerar par de chaves SSH
# ---------------------------------------------------------------------------
echo "[3/5] Gerar par de chaves SSH (ed25519)..."
sudo -u "$USERNAME" mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
sudo -u "$USERNAME" ssh-keygen -t ed25519 -C "$KEY_COMMENT" -f "$KEY_PATH" -N "$KEY_PASSPHRASE"

# ---------------------------------------------------------------------------
# 4. Autorizar chave publica
# ---------------------------------------------------------------------------
echo "[4/5] Autorizar chave publica no servidor..."
cat "$KEY_PATH.pub" >> "$SSH_DIR/authorized_keys"
chown "$USERNAME:$USERNAME" "$SSH_DIR/authorized_keys"
chmod 600 "$SSH_DIR/authorized_keys"

# ---------------------------------------------------------------------------
# 5. Mostrar chave privada e apagar do disco (exibida uma unica vez)
# ---------------------------------------------------------------------------
echo "[5/5] Chave privada (copiar agora — sera apagada do disco em seguida):"
echo ""
echo "-------- INICIO DA CHAVE PRIVADA --------"
cat "$KEY_PATH"
echo "--------- FIM DA CHAVE PRIVADA ----------"
echo ""
rm -f "$KEY_PATH"

# ---------------------------------------------------------------------------
# Resumo final
# ---------------------------------------------------------------------------
echo "============================================"
echo " Utilizador '$USERNAME' criado com sucesso!"
echo "============================================"
echo ""
echo "  Ficheiros no servidor:"
echo "    Chave publica:   $KEY_PATH.pub"
echo "    Authorized keys: $SSH_DIR/authorized_keys"
echo ""
echo "  ATENCAO: A chave privada foi exibida acima e apagada do disco."
echo "  Se nao a copiar, precisará de recriar o usuário.."
echo ""

if $SUDO_ENABLED; then
    echo "  AVISO: Este utilizador tem sudo SEM password."
    echo "  Para remover o acesso sudo, executa:"
    echo ""
    echo "    sudo rm /etc/sudoers.d/$USERNAME"
    echo ""
fi

echo "  Para testar a conexão SSH localmente:"
echo "    ssh -i $KEY_PATH $USERNAME@localhost"
echo ""
