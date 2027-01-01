#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# create-ssh-user.sh
# Cria um usuário Linux com par de chaves SSH.
#
# Ordem: validar tudo -> gerar a chave num diretório temporário -> criar o
# usuário -> autorizar a chave -> sudoers -> mostrar a chave privada.
# Se algo falhar no meio, o que esta execução criou é desfeito.
# ---------------------------------------------------------------------------

SCRIPT_NAME="$(basename "$0")"
SUDO_ENABLED=true
HOME_BASE=""
KEY_COMMENT=""
KEY_PASSPHRASE=""
GENERATE_PASSPHRASE=false
COPY_PASSPHRASE=false

TMP_DIR=""
USER_CREATED=false
SUDOERS_CREATED=false
DONE=false

usage() {
    cat <<EOF
Uso: $SCRIPT_NAME [opções] <username>

Cria um usuário com par de chaves SSH pronto para automação (N8N, CI/CD, etc).

Parâmetros:
  <username>                  Nome do usuário a criar (obrigatório).
                              Minúsculas, números, "_" e "-"; até 32 caracteres.

Opções:
  -h, --help                  Mostra esta ajuda
  --no-sudo                   Não adiciona o usuário ao sudoers
  --home-dir <path>           Diretório home, caminho absoluto que ainda não
                              exista (default: /home/<username>)
  --comment <text>            Comentário da chave SSH (default: <username>)
  --passphrase <passphrase>   Passphrase da chave SSH (default: sem passphrase).
                              Fica visível no "ps" e no histórico do shell.
  --generate-passphrase       Gera uma passphrase aleatória forte (128 bits) e
                              mostra uma única vez, depois da chave
  --copy                      Com --generate-passphrase: envia a passphrase para
                              a área de transferência do seu terminal (OSC 52)

Exemplos:
  $SCRIPT_NAME n8n
  $SCRIPT_NAME --no-sudo deploy
  $SCRIPT_NAME --home-dir /opt/n8n --comment "n8n@meuservidor" n8n
  $SCRIPT_NAME --generate-passphrase --copy deploy
EOF
    exit 0
}

die() {
    echo "Erro: $*" >&2
    exit 1
}

# Roda em qualquer saída: apaga o temporário e, se não terminou, desfaz.
cleanup() {
    local rc=$?
    set +e
    trap '' INT TERM HUP PIPE

    [[ -n "$TMP_DIR" ]] && rm -rf -- "$TMP_DIR"

    if ! $DONE; then
        if $SUDOERS_CREATED; then
            rm -f -- "/etc/sudoers.d/$USERNAME"
        fi
        # Seguro usar -r: o script recusa um home que já exista.
        if $USER_CREATED && id "$USERNAME" &>/dev/null; then
            echo "Falhou: desfazendo a criação do usuário '$USERNAME'..." >&2
            userdel -r "$USERNAME" >/dev/null 2>&1
            id "$USERNAME" &>/dev/null &&
                echo "Atenção: não consegui remover '$USERNAME'; remova à mão." >&2
        fi
    fi
    exit "$rc"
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
            [[ -z "${2:-}" || "$2" == --* ]] && die "--home-dir requer um caminho."
            HOME_BASE="$2"
            shift 2
            ;;
        --comment)
            [[ -z "${2:-}" || "$2" == --* ]] && die "--comment requer um valor."
            KEY_COMMENT="$2"
            shift 2
            ;;
        --passphrase)
            [[ -z "${2:-}" || "$2" == --* ]] && die "--passphrase requer um valor."
            KEY_PASSPHRASE="$2"
            shift 2
            ;;
        --generate-passphrase)
            GENERATE_PASSPHRASE=true
            shift
            ;;
        --copy)
            COPY_PASSPHRASE=true
            shift
            ;;
        -*)
            die "opção desconhecida '$1'. Use '$SCRIPT_NAME --help'."
            ;;
        *)
            [[ -n "$USERNAME" ]] && die "indique apenas um username."
            USERNAME="$1"
            shift
            ;;
    esac
done

# ---------------------------------------------------------------------------
# Validações: nada é alterado no sistema antes de todas passarem
# ---------------------------------------------------------------------------
[[ -z "$USERNAME" ]] && die "o username é obrigatório. Use '$SCRIPT_NAME --help'."

# Sem ponto: o sudo ignora arquivos com ponto em /etc/sudoers.d.
# LC_ALL=C impede que [a-z] aceite maiúsculas ou acentos em alguns locales.
valid_username() {
    local LC_ALL=C
    [[ "$1" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]
}
valid_username "$USERNAME" ||
    die "username inválido '$USERNAME' (minúsculas, números, '_' e '-'; até 32)."

if $GENERATE_PASSPHRASE && [[ -n "$KEY_PASSPHRASE" ]]; then
    die "use --passphrase ou --generate-passphrase, não os dois."
fi
if $COPY_PASSPHRASE && ! $GENERATE_PASSPHRASE; then
    die "--copy só vale junto com --generate-passphrase."
fi
[[ "$KEY_PASSPHRASE" == *[[:cntrl:]]* ]] && die "--passphrase não aceita caracteres de controle."

[[ "$(id -u)" -eq 0 ]] || die "este script precisa rodar como root (ou com sudo)."

REQUIRED=(useradd userdel ssh-keygen install getent mktemp stat awk wc tr env)
$SUDO_ENABLED && REQUIRED+=(sudo visudo)
$GENERATE_PASSPHRASE && REQUIRED+=(od tr base64)
[[ -n "$KEY_PASSPHRASE" ]] || $GENERATE_PASSPHRASE && REQUIRED+=(setsid)
for cmd in "${REQUIRED[@]}"; do
    command -v "$cmd" >/dev/null 2>&1 || die "comando '$cmd' não encontrado."
done
if $SUDO_ENABLED && [[ ! -d /etc/sudoers.d ]]; then
    die "/etc/sudoers.d não existe."
fi

USER_HOME="${HOME_BASE:-/home/$USERNAME}"
[[ "$USER_HOME" == /* ]] || die "--home-dir precisa ser um caminho absoluto."
[[ "$USER_HOME" == *:* || "$USER_HOME" == *$'\n'* ]] && die "--home-dir tem caractere inválido."
[[ "$USER_HOME/" == */../* || "$USER_HOME/" == */./* ]] && die "--home-dir não aceita '.' nem '..'."
while [[ "$USER_HOME" == */ && "$USER_HOME" != "/" ]]; do USER_HOME="${USER_HOME%/}"; done

KEY_COMMENT="${KEY_COMMENT:-$USERNAME}"
# Uma quebra de linha viraria outra chave no authorized_keys.
[[ "$KEY_COMMENT" == *[[:cntrl:]]* ]] && die "--comment não aceita caracteres de controle."
SSH_DIR="$USER_HOME/.ssh"
PUB_PATH="$SSH_DIR/$USERNAME.pub"
SUDOERS_FILE="/etc/sudoers.d/$USERNAME"

id "$USERNAME" &>/dev/null && die "o usuário '$USERNAME' já existe."
getent group "$USERNAME" >/dev/null && die "o grupo '$USERNAME' já existe."

# Um home antigo pode guardar chaves que continuariam autorizadas.
[[ -e "$USER_HOME" || -L "$USER_HOME" ]] &&
    die "'$USER_HOME' já existe. Remova-o ou escolha outro com --home-dir."

# Uma regra que sobrou de um usuário apagado valeria para o novo, mesmo
# com --no-sudo.
[[ -e "$SUDOERS_FILE" || -L "$SUDOERS_FILE" ]] &&
    die "'$SUDOERS_FILE' já existe (sobra de um usuário anterior?). Revise e remova."
if grep -rqsE "^[[:space:]]*${USERNAME}[[:space:]]" /etc/sudoers /etc/sudoers.d; then
    die "já há uma regra de sudo para '$USERNAME' em /etc/sudoers ou /etc/sudoers.d."
fi

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
trap 'exit 141' PIPE

echo "============================================"
echo " Criar usuário SSH: $USERNAME"
echo "============================================"
echo "  Home:       $USER_HOME"
echo "  Sudo:       $( $SUDO_ENABLED && echo 'Sim (sem senha)' || echo 'Não' )"
echo "  Comentário: $KEY_COMMENT"
if $GENERATE_PASSPHRASE; then
    KEY_PASSPHRASE="$(od -An -tx1 -N16 /dev/urandom | tr -d ' \n')"
    [[ ${#KEY_PASSPHRASE} -eq 32 ]] || die "falha ao gerar a passphrase."
    echo "  Passphrase: Sim (gerada)"
else
    echo "  Passphrase: $( [[ -n "$KEY_PASSPHRASE" ]] && echo 'Sim' || echo 'Não' )"
fi
echo "============================================"
echo ""

# ---------------------------------------------------------------------------
# 1. Gerar a chave fora do home (em memória, se /dev/shm existir)
# ---------------------------------------------------------------------------
echo "[1/5] Gerar par de chaves SSH (ed25519)..."
umask 077
if [[ -d /dev/shm && -w /dev/shm ]]; then
    TMP_DIR="$(mktemp -d /dev/shm/ssh-user.XXXXXX)"
else
    TMP_DIR="$(mktemp -d)"
fi
KEYGEN=(ssh-keygen -q -t ed25519 -C "$KEY_COMMENT" -f "$TMP_DIR/key")
if [[ -z "$KEY_PASSPHRASE" ]]; then
    "${KEYGEN[@]}" -N ""
else
    # Pela entrada padrão, para a passphrase não aparecer no "ps". O setsid
    # tira o terminal, senão o ssh-keygen perguntaria nele.
    printf '%s\n%s\n' "$KEY_PASSPHRASE" "$KEY_PASSPHRASE" |
        env -u DISPLAY -u SSH_ASKPASS SSH_ASKPASS_REQUIRE=never setsid -w "${KEYGEN[@]}" >/dev/null 2>"$TMP_DIR/keygen.err" ||
        die "ssh-keygen falhou: $(cat "$TMP_DIR/keygen.err")"
    if ssh-keygen -y -P "" -f "$TMP_DIR/key" >/dev/null 2>&1; then
        die "a chave saiu sem passphrase; abortando."
    fi
fi

# ---------------------------------------------------------------------------
# 2. Criar usuário
# ---------------------------------------------------------------------------
echo "[2/5] Criar usuário '$USERNAME'..."
umask 022
# O useradd antigo (Ubuntu 18.04, Debian 10) não cria os diretórios pais.
mkdir -p -- "$(dirname -- "$USER_HOME")"
# A flag vem antes: um sinal durante o useradd também precisa desfazer.
USER_CREATED=true
useradd -m -d "$USER_HOME" -s /bin/bash "$USERNAME" || {
    rc=$?
    # Nestes códigos o useradd não criou nada: não há o que desfazer.
    case $rc in 4|6|9) USER_CREATED=false ;; esac
    exit "$rc"
}
GROUP="$(id -gn "$USERNAME")"

# Se o home surgiu entre a validação e o useradd, ele não é deste usuário.
if [[ -L "$USER_HOME" || -L "$SSH_DIR" || "$(stat -c %U "$USER_HOME")" != "$USERNAME" ]]; then
    die "'$USER_HOME' não foi criado por esta execução; abortando."
fi

# ---------------------------------------------------------------------------
# 3. Autorizar a chave pública
# ---------------------------------------------------------------------------
echo "[3/5] Autorizar a chave pública..."
install -d -m 700 -o "$USERNAME" -g "$GROUP" "$SSH_DIR"
# Preserva chaves que o /etc/skel tenha colocado (ex.: a do administrador).
SKEL_KEYS=0
if [[ -f "$SSH_DIR/authorized_keys" ]]; then
    SKEL_KEYS="$(awk '!/^[ \t]*(#|$)/' "$SSH_DIR/authorized_keys" | wc -l | tr -d ' ')"
fi
{
    if [[ -f "$SSH_DIR/authorized_keys" ]]; then awk 1 "$SSH_DIR/authorized_keys"; fi
    cat "$TMP_DIR/key.pub"
} > "$TMP_DIR/authorized_keys"
install -m 600 -o "$USERNAME" -g "$GROUP" "$TMP_DIR/authorized_keys" "$SSH_DIR/authorized_keys"
install -m 644 -o "$USERNAME" -g "$GROUP" "$TMP_DIR/key.pub" "$PUB_PATH"

# ---------------------------------------------------------------------------
# 4. Sudoers (se ativado)
# ---------------------------------------------------------------------------
if $SUDO_ENABLED; then
    echo "[4/5] Adicionar ao sudoers sem senha..."
    echo "$USERNAME ALL=(ALL) NOPASSWD:ALL" > "$TMP_DIR/sudoers"
    visudo -cf "$TMP_DIR/sudoers" >/dev/null
    SUDOERS_CREATED=true
    install -m 440 -o root -g root "$TMP_DIR/sudoers" "$SUDOERS_FILE"
else
    echo "[4/5] Sudo desativado — pulando..."
    # Regras de grupo, em lista ou por alias também dão sudo: quem sabe é o sudo.
    if command -v sudo >/dev/null 2>&1; then
        SUDO_LIST="$(LC_ALL=C sudo -n -l -U "$USERNAME" 2>&1)" || die "não consegui conferir o sudo de '$USERNAME'."
        [[ "$SUDO_LIST" == *"is not allowed to run sudo"* ]] ||
            die "já existe regra de sudo que vale para '$USERNAME'. Veja /etc/sudoers e /etc/sudoers.d."
    fi
fi

# ---------------------------------------------------------------------------
# 5. Mostrar a chave privada (uma única vez)
# ---------------------------------------------------------------------------
echo "[5/5] Chave privada (copie agora — não será mostrada de novo):"
echo ""
echo "-------- INICIO DA CHAVE PRIVADA --------"
cat "$TMP_DIR/key"
echo "--------- FIM DA CHAVE PRIVADA ----------"
echo ""
if $GENERATE_PASSPHRASE; then
    echo "Passphrase da chave (guarde separada da chave; não será mostrada de novo):"
    echo ""
    echo "$KEY_PASSPHRASE"
    echo ""
fi
DONE=true

# Depois do DONE: falhar ao copiar não desfaz nada.
if $COPY_PASSPHRASE; then
    B64="$(printf '%s' "$KEY_PASSPHRASE" | base64 | tr -d '\n')"
    if printf '\033]52;c;%s\a' "$B64" 2>/dev/null >/dev/tty; then
        echo "Passphrase enviada ao terminal para copiar (se ele aceitar OSC 52)."
    else
        echo "Sem terminal: não foi possível copiar; copie a passphrase acima." >&2
    fi
    echo ""
fi

# ---------------------------------------------------------------------------
# Resumo final
# ---------------------------------------------------------------------------
echo "============================================"
echo " Usuário '$USERNAME' criado com sucesso!"
echo "============================================"
echo ""
echo "  Arquivos no servidor:"
echo "    Chave pública:   $PUB_PATH"
echo "    Authorized keys: $SSH_DIR/authorized_keys"
echo ""
if [[ "$SKEL_KEYS" -gt 0 ]]; then
    echo "  AVISO: $SKEL_KEYS chave(s) do /etc/skel também autorizada(s) neste usuário."
    echo ""
fi
echo "  ATENÇÃO: a chave privada não fica no servidor."
echo "  Se não copiar, remova o usuário e crie de novo."
echo ""

if $SUDO_ENABLED; then
    echo "  AVISO: este usuário tem sudo SEM senha."
    echo "  Para remover só o acesso sudo:"
    echo ""
    echo "    sudo rm $SUDOERS_FILE"
    echo ""
fi

echo "  Para remover o usuário por completo:"
echo ""
if $SUDO_ENABLED; then
    echo "    sudo rm -f $SUDOERS_FILE"
fi
echo "    sudo userdel -r $USERNAME"
echo ""
echo "  Para testar, salve a chave privada num arquivo na sua máquina e:"
echo "    chmod 600 ./${USERNAME}_key"
echo "    ssh -i ./${USERNAME}_key $USERNAME@<ip-do-servidor>"
echo ""
