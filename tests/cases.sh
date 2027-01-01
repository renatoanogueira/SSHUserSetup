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

# Debian 10 saiu dos repositórios normais.
if grep -q 'VERSION_CODENAME=buster' /etc/os-release; then
    sed -i -e 's/deb\.debian\.org/archive.debian.org/g' -e 's/security\.debian\.org/archive.debian.org/g' -e '/buster-updates/d' /etc/apt/sources.list
fi
# Debian 11: os pacotes de segurança já saíram do espelho.
if grep -q 'VERSION_CODENAME=bullseye' /etc/os-release; then
    sed -i '/security/d' /etc/apt/sources.list
fi
apt-get update -qq >/dev/null
apt-get install -y -qq openssh-client openssh-server >/dev/null 2>&1 ||
    { echo "FAIL - não consegui instalar o openssh"; exit 1; }
ssh -V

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

echo "# passphrase gerada"
pass_of() { grep -A2 '^Passphrase da chave' /tmp/out | tail -n 1; }
check "--generate-passphrase" create --generate-passphrase g1
P1="$(pass_of)"
# shellcheck disable=SC2016  # expande só quando rodar
check "  tem 32 caracteres hex" bash -c '[[ "$1" =~ ^[0-9a-f]{32}$ ]]' _ "$P1"
check "  abre a chave" ssh-keygen -y -P "$P1" -f /tmp/key
check "  chave não abre sem ela" bash -c '! ssh-keygen -y -P "" -f /tmp/key'
cp /tmp/key /tmp/g1; ssh-keygen -p -q -P "$P1" -N "" -f /tmp/g1 >/dev/null
check "  login SSH com a chave" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -i /tmp/g1 g1@127.0.0.1 true
check "segunda geração" create --generate-passphrase --no-sudo g2
check "  valor diferente" test "$(pass_of)" != "$P1"

mkdir -p /tmp/fake
printf '#!/bin/bash\necho "$@" >>/tmp/argv\nexec /usr/bin/ssh-keygen "$@"\n' >/tmp/fake/ssh-keygen; chmod +x /tmp/fake/ssh-keygen
: >/tmp/argv
PATH="/tmp/fake:$PATH" DISPLAY=:0 SSH_ASKPASS=/bin/false check "com DISPLAY e SSH_ASKPASS definidos" create --passphrase "segredo-no-stdin-123" g3
check "  passphrase fora dos argumentos do ssh-keygen" bash -c '! grep -q segredo-no-stdin-123 <(head -n 1 /tmp/argv)'
check "  e abre a chave" ssh-keygen -y -P "segredo-no-stdin-123" -f /tmp/key
# shellcheck disable=SC2016  # expande só quando rodar
printf '#!/bin/bash\n[[ $1 == -y ]] && exec /usr/bin/ssh-keygen "$@"\nexec /usr/bin/ssh-keygen -q -t ed25519 -N "" -f "${!#}" >/dev/null\n' >/tmp/fake/ssh-keygen
PATH="/tmp/fake:$PATH" run_fail "chave sem cifra é rejeitada" --generate-passphrase g4
check "  ...nada criado" clean g4
rm -rf /tmp/fake

echo "# --copy"
script -qec "bash $S --generate-passphrase --copy g5" /tmp/tty.log </dev/null >/dev/null 2>&1
P5="$(tr -d '\r' </tmp/tty.log | grep -A2 '^Passphrase da chave' | tail -n 1)"
check "com terminal: envia a sequência OSC 52" grep -qF "]52;c;$(printf '%s' "$P5" | base64 | tr -d '\n')" /tmp/tty.log
check "sem terminal: avisa e não desfaz" bash -c "setsid -w bash $S --generate-passphrase --copy g6 >/tmp/out 2>&1 </dev/null && id g6 && grep -q 'Sem terminal' /tmp/out"
run_fail "--copy sozinho" --copy g7
run_fail "as duas opções de passphrase" --passphrase abcdefgh --generate-passphrase g7
check "  ...nada criado" clean g7

echo "# remover e emitir de novo"
# Executa exatamente os comandos de remoção que o script imprime.
remove_as_printed() {
    sed -n '/remover o usuário por completo/,/Para testar/p' /tmp/out | grep -E '^ +sudo ' >/tmp/rm.sh
    [[ -s /tmp/rm.sh ]] && bash /tmp/rm.sh
}
reissue() {
    local u="$1"; shift
    check "$u: primeira emissão" create "$@" "$u"
    cp /tmp/key /tmp/old
    check "$u: chave entra" login "$u" true
    check "$u: remoção pelos comandos impressos" remove_as_printed
    check "$u: nada sobrou" clean "$u"
    check "$u: segunda emissão" create "$@" "$u"
    check "$u: chave nova entra" login "$u" true
    cp /tmp/old /tmp/key
    check "$u: chave antiga é recusada" bash -c "! ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -i /tmp/key $u@127.0.0.1 true"
}
reissue re1
reissue re2 --no-sudo

echo "# correções da revisão"
run_fail "passphrase com retorno de carro" --passphrase $'abcde\rabcde' h1
check "  ...nada criado" clean h1
mkdir -p /tmp/fake
# shellcheck disable=SC2016  # expande só quando rodar
printf '#!/bin/bash\n/usr/sbin/useradd "$@"; exit 10\n' >/tmp/fake/useradd; chmod +x /tmp/fake/useradd
PATH="/tmp/fake:$PATH" run_fail "useradd cria e sai com 10" h2
check "  ...desfeito" clean h2
rm -rf /tmp/fake

echo "# /etc/skel com authorized_keys"
mkdir -p /etc/skel/.ssh; echo "# chave do admin" >/etc/skel/.ssh/authorized_keys
check "cria com skel" create skel
check "  preserva o conteúdo do skel" grep -q "chave do admin" /home/skel/.ssh/authorized_keys
check "  sem aviso se o skel só tem comentário" bash -c '! grep -q "do /etc/skel" /tmp/out'
ssh-keygen -q -t ed25519 -N "" -f /tmp/adm; cp /tmp/adm.pub /etc/skel/.ssh/authorized_keys
check "cria com chave no skel" create skel2
check "  avisa da chave extra" grep -q "1 chave(s) do /etc/skel" /tmp/out
check "  login SSH" test "$(login skel2 'id -un')" = skel2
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
