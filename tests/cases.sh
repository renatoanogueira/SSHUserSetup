#!/usr/bin/env bash
# Roda DENTRO de um container descartável (cria e apaga usuários). Ver run.sh.
[[ -f /.dockerenv ]] || { echo "Só rode via tests/run.sh."; exit 1; }
export DEBIAN_FRONTEND=noninteractive
S=/s/create-ssh-user.sh
PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); echo "ok   - $1"; }
nok() { FAIL=$((FAIL + 1)); echo "FAIL - $1"; }
check() { local name="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$name"; else nok "$name"; fi; }

# Nada sobrou do usuário $1 (home em /home/$1) nem temporário.
clean() {
    ! id "$1" &>/dev/null && ! getent group "$1" >/dev/null &&
        [[ ! -e "/home/$1" && ! -e "/etc/sudoers.d/$1" ]] &&
        ! compgen -G '/dev/shm/ssh-user.*' >/dev/null
}
# O script deve recusar ou falhar: run_fail <nome> <args...>
run_fail() {
    local name="$1"; shift
    if bash "$S" "$@" >/tmp/out 2>&1; then nok "$name (rc=0)"; cat /tmp/out; else ok "$name"; fi
}
# Cria e guarda a chave em /tmp/key
create() {
    bash "$S" "$@" >/tmp/out 2>&1 || { cat /tmp/out; return 1; }
    sed -n '/^-----BEGIN/,/^-----END/p' /tmp/out >/tmp/key
    chmod 600 /tmp/key
}
login() { ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -i /tmp/key "$1@127.0.0.1" "$2"; }

apt-get update -qq >/dev/null
apt-get install -y -qq openssh-client openssh-server >/dev/null 2>&1

echo "# sem o binário sudo"
check "--no-sudo funciona sem sudo instalado" create --no-sudo semsudo
run_fail "com sudo e sem o binário: recusa" comsudo
check "  ...e não cria nada" clean comsudo

apt-get install -y -qq sudo >/dev/null 2>&1
ssh-keygen -A >/dev/null
mkdir -p /run/sshd
/usr/sbin/sshd

echo "# caminho feliz"
check "cria usuário com sudo" create basico
check "  login SSH e sudo como root" test "$(login basico 'sudo -n id -u')" = 0
check "  permissões" test "$(stat -c '%a %U' /home/basico/.ssh /home/basico/.ssh/authorized_keys /etc/sudoers.d/basico | tr '\n' ,)" = "700 basico,600 basico,440 root,"
check "  chave privada não ficou no home" test ! -e /home/basico/.ssh/basico
check "  temporário apagado" bash -c '! compgen -G "/dev/shm/ssh-user.*"'
check "cria com --no-sudo" create --no-sudo limitado
check "  login SSH" test "$(login limitado 'id -un')" = limitado
check "  sem sudo" bash -c '! sudo -l -U limitado | grep -q NOPASSWD'
check "home personalizado (pais inexistentes)" create --home-dir /srv/a/b/ custom
# shellcheck disable=SC2016  # $HOME é expandido no lado do SSH
check "  login SSH" test "$(login custom 'echo $HOME')" = /srv/a/b
check "com passphrase" create --passphrase "uma-frase-longa" frase
check "  chave está cifrada" bash -c '! ssh-keygen -y -P "" -f /tmp/key'
check "  passphrase abre a chave" ssh-keygen -y -P "uma-frase-longa" -f /tmp/key

echo "# recusas"
run_fail "nome com ponto" john.doe
check "  ...e não cria nada" clean john.doe
run_fail "nome com maiúscula" Joao
run_fail "usuário existente" basico
check "  ...e o existente continua" id basico
create orfao >/dev/null; userdel -r orfao >/dev/null 2>&1
run_fail "sudoers órfão com --no-sudo" --no-sudo orfao
check "  ...usuário não criado" bash -c '! id orfao'
check "  ...arquivo órfão intacto" test -f /etc/sudoers.d/orfao
echo "outro ALL=(ALL) NOPASSWD:ALL" >/etc/sudoers.d/regra-avulsa; chmod 440 /etc/sudoers.d/regra-avulsa
run_fail "regra de sudo em arquivo com outro nome" --no-sudo outro
rm /etc/sudoers.d/regra-avulsa
mkdir -p /opt/app; echo dado >/opt/app/arquivo
run_fail "home já existente" --home-dir /opt/app app
check "  ...conteúdo intacto" grep -q dado /opt/app/arquivo
check "  ...usuário não criado" bash -c '! id app && [ ! -e /etc/sudoers.d/app ]'
run_fail "home relativo" --home-dir rel rel
groupadd jagrupo
run_fail "grupo já existente" jagrupo

echo "# regras de sudo que só o sudo enxerga, com --no-sudo"
sudo_rule() { printf '%b\n' "$1" >/etc/sudoers.d/velho; chmod 440 /etc/sudoers.d/velho; }
for caso in 'alfa|%alfa ALL=(ALL) NOPASSWD:ALL' 'beta|outro,beta ALL=(ALL) NOPASSWD:ALL' 'gama|User_Alias OPS = gama\nOPS ALL=(ALL) NOPASSWD:ALL'; do
    u="${caso%%|*}"; sudo_rule "${caso#*|}"
    run_fail "--no-sudo com regra para $u" --no-sudo "$u"
    check "  ...limpo" clean "$u"
    rm /etc/sudoers.d/velho
done

echo "# entradas recusadas"
run_fail "comentário com quebra de linha" --comment $'a\nssh-ed25519 AAAA b' c1
check "  ...não cria nada" clean c1
run_fail "opção engolida como valor" --passphrase --no-sudo c2
run_fail "home com .." --home-dir /srv/x/.. c3

echo "# /etc/skel com authorized_keys"
mkdir -p /etc/skel/.ssh; echo "# chave do admin" >/etc/skel/.ssh/authorized_keys
check "cria com skel" create skel
check "  preserva o conteúdo do skel" grep -q "chave do admin" /home/skel/.ssh/authorized_keys
check "  login SSH" test "$(login skel 'id -un')" = skel
rm -rf /etc/skel/.ssh

echo "# falhas injetadas (tudo deve ser desfeito)"
# fake <comando> <corpo>: sobrepõe um comando no PATH
fake() { mkdir -p /tmp/fake; printf '#!/bin/bash\n%s\n' "$2" >"/tmp/fake/$1"; chmod +x "/tmp/fake/$1"; }
inject() {
    local name="$1" user="$2"
    PATH="/tmp/fake:$PATH" run_fail "$name" "$user"
    check "  ...limpo" clean "$user"
    rm -rf /tmp/fake
}
# shellcheck disable=SC2016  # o corpo dos fakes expande só quando eles rodam
{
fake ssh-keygen 'exit 1';                inject "ssh-keygen falha" f2
fake visudo 'exit 1';                    inject "visudo falha" f3
fake install 'exit 1';                   inject "falha logo após o useradd" f4
fake visudo 'kill -TERM $PPID; exit 0';  inject "TERM no meio" f5
fake useradd '/usr/sbin/useradd "$@"; kill -TERM $PPID'; inject "TERM durante o useradd" f6
fake cat 'case "$1" in */key) exit 1;; esac; exec /bin/cat "$@"'; inject "falha ao mostrar a chave" f7
}

bash "$S" f8 2>/tmp/err | grep -q -m1 "3/5"
check "stdout fechado: entra no rollback" grep -q desfazendo /tmp/err
check "stdout fechado: desfaz" clean f8

# home que aparece entre a validação e o useradd, com .ssh apontando para o root
mkdir -p /root/.ssh
fake useradd 'mkdir -p /tmp/casa; ln -s /root/.ssh /tmp/casa/.ssh; exec /usr/sbin/useradd "$@"'
PATH="/tmp/fake:$PATH" run_fail "home surgido no meio" --home-dir /tmp/casa f9
check "  ...usuário desfeito" bash -c '! id f9 && [ ! -e /etc/sudoers.d/f9 ]'
check "  .../root/.ssh intacto" test "$(stat -c %U /root/.ssh)" = root
rm -rf /tmp/fake /tmp/casa

echo "# sem USERGROUPS"
sed -i 's/^USERGROUPS_ENAB.*/USERGROUPS_ENAB no/' /etc/login.defs
check "cria com USERGROUPS_ENAB no" create semgrupo
check "  login SSH" test "$(login semgrupo 'id -un')" = semgrupo

echo
echo "$PASS ok, $FAIL falhas"
[[ $FAIL -eq 0 ]]
