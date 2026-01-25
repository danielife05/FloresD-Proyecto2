#!/bin/bash

# ============================================================================
# PROYECTO 2: SERVICIO INTEGRADO DE DIRECTORIO Y AUTENTICACIÓN
# Facultad de Ingeniería de Sistemas - EPN
# Autor: Flores Daniel
# ============================================================================

# Configuración
DOMAIN="fis.epn.edu.ec"
REALM="FIS.EPN.EDU.EC"
LDAP_BASE="dc=fis,dc=epn,dc=edu,dc=ec"
ADMIN_PASS="FIS2026Seguro!"
HOSTNAME_FULL="directorio.fis.epn.edu.ec"
MYIP=$(hostname -I | awk '{print $1}')

echo "========================================================================"
echo "SERVICIO INTEGRADO DE DIRECTORIO Y AUTENTICACIÓN - FIS EPN"
echo "Dominio: $DOMAIN | IP: $MYIP"
echo "========================================================================"

[ "$EUID" -ne 0 ] && { echo "Ejecute como root: sudo bash $0"; exit 1; }

# ============================================================================
# 1. PREPARACIÓN DEL SISTEMA
# ============================================================================
echo "[1/6] Preparando sistema..."

hostnamectl set-hostname "$HOSTNAME_FULL"
timedatectl set-timezone America/Guayaquil

cat > /etc/hosts << EOF
127.0.0.1   localhost
$MYIP       $HOSTNAME_FULL directorio kerberos ldap ntp
EOF

setenforce 0 2>/dev/null || true
systemctl stop firewalld 2>/dev/null || true
systemctl disable firewalld 2>/dev/null || true

# ============================================================================
# 2. INSTALACIÓN DE PAQUETES
# ============================================================================
echo "[2/6] Instalando paquetes..."

dnf install -y chrony bind bind-utils openldap openldap-servers openldap-clients \
    krb5-server krb5-workstation words 2>&1 | grep -E "(Installing|Complete)" || true

# ============================================================================
# 3. CONFIGURACIÓN NTP (CHRONY)
# ============================================================================
echo "[3/6] Configurando NTP..."

cat > /etc/chrony.conf << EOF
server 0.south-america.pool.ntp.org iburst
server 1.south-america.pool.ntp.org iburst
allow 10.0.0.0/8
allow 192.168.0.0/16
driftfile /var/lib/chrony/drift
makestep 1.0 -1
rtcsync
EOF

systemctl enable --now chronyd
chronyc -a makestep

# ============================================================================
# 4. CONFIGURACIÓN DNS (BIND)
# ============================================================================
echo "[4/6] Configurando DNS..."

cat > /etc/named.conf << EOF
options {
    listen-on port 53 { any; };
    directory "/var/named";
    allow-query { any; };
    recursion yes;
    dnssec-validation no;
};

zone "$DOMAIN" IN {
    type master;
    file "fis.zone";
};
EOF

cat > /var/named/fis.zone << EOF
\$TTL 86400
@   IN  SOA  $HOSTNAME_FULL. admin.$DOMAIN. ( 1 3600 1800 604800 86400 )
@   IN  NS   $HOSTNAME_FULL.
@   IN  A    $MYIP
directorio  IN  A    $MYIP
kerberos    IN  A    $MYIP
ldap        IN  A    $MYIP
ntp         IN  A    $MYIP
_kerberos._tcp      IN SRV 0 0 88  $HOSTNAME_FULL.
_kerberos._udp      IN SRV 0 0 88  $HOSTNAME_FULL.
_ldap._tcp          IN SRV 0 0 389 $HOSTNAME_FULL.
_kerberos           IN TXT "$REALM"
EOF

chown named:named /var/named/fis.zone
systemctl enable --now named

cat > /etc/resolv.conf << EOF
nameserver 127.0.0.1
search $DOMAIN
EOF

# ============================================================================
# 5. CONFIGURACIÓN KERBEROS
# ============================================================================
echo "[5/6] Configurando Kerberos..."

cat > /etc/krb5.conf << EOF
[libdefaults]
 default_realm = $REALM
 dns_lookup_kdc = false

[realms]
 $REALM = {
  kdc = $HOSTNAME_FULL
  admin_server = $HOSTNAME_FULL
 }

[domain_realm]
 .$DOMAIN = $REALM
 $DOMAIN = $REALM
EOF

cat > /var/kerberos/krb5kdc/kdc.conf << EOF
[realms]
 $REALM = {
  acl_file = /var/kerberos/krb5kdc/kadm5.acl
  supported_enctypes = aes256-cts:normal aes128-cts:normal
 }
EOF

echo "*/admin@$REALM  *" > /var/kerberos/krb5kdc/kadm5.acl

rm -f /var/kerberos/krb5kdc/principal* /var/kerberos/krb5kdc/.k5.* 2>/dev/null
kdb5_util create -s -r "$REALM" -P "$ADMIN_PASS"

# Usuarios
kadmin.local -q "addprinc -pw $ADMIN_PASS admin/admin"
kadmin.local -q "addprinc -pw FISEstudiante2026 labfis"
kadmin.local -q "addprinc -pw FISProfesor2026 docente.fis"

systemctl enable --now krb5kdc kadmin

# ============================================================================
# 6. CONFIGURACIÓN LDAP
# ============================================================================
echo "[6/6] Configurando LDAP..."

systemctl stop slapd 2>/dev/null || true
rm -rf /etc/openldap/slapd.d/* /var/lib/ldap/* 2>/dev/null

mkdir -p /var/lib/ldap /etc/openldap/slapd.d
chown -R ldap:ldap /var/lib/ldap

ADMIN_HASH=$(slappasswd -s "$ADMIN_PASS")

cat > /etc/openldap/slapd.conf << EOF
include /etc/openldap/schema/core.schema
include /etc/openldap/schema/cosine.schema
include /etc/openldap/schema/inetorgperson.schema
include /etc/openldap/schema/nis.schema

database mdb
suffix "$LDAP_BASE"
rootdn "cn=admin,$LDAP_BASE"
rootpw $ADMIN_HASH
directory /var/lib/ldap

index objectClass eq
index uid eq
EOF

slaptest -u -f /etc/openldap/slapd.conf -F /etc/openldap/slapd.d/
chown -R ldap:ldap /etc/openldap/slapd.d

systemctl enable --now slapd
sleep 2

# Estructura LDAP
cat > /tmp/init.ldif << EOF
dn: $LDAP_BASE
objectClass: dcObject
objectClass: organization
o: FIS-EPN
dc: fis

dn: ou=usuarios,$LDAP_BASE
objectClass: organizationalUnit
ou: usuarios

dn: ou=grupos,$LDAP_BASE
objectClass: organizationalUnit
ou: grupos

dn: cn=estudiantes,ou=grupos,$LDAP_BASE
objectClass: posixGroup
cn: estudiantes
gidNumber: 10001

dn: cn=docentes,ou=grupos,$LDAP_BASE
objectClass: posixGroup
cn: docentes
gidNumber: 10002

dn: uid=labfis,ou=usuarios,$LDAP_BASE
objectClass: inetOrgPerson
objectClass: posixAccount
uid: labfis
cn: Laboratorio FIS
sn: FIS
mail: labfis@epn.edu.ec
uidNumber: 2001
gidNumber: 10001
homeDirectory: /home/labfis

dn: uid=docente.fis,ou=usuarios,$LDAP_BASE
objectClass: inetOrgPerson
objectClass: posixAccount
uid: docente.fis
cn: Docente FIS
sn: Docente
mail: docente.fis@epn.edu.ec
uidNumber: 2002
gidNumber: 10002
homeDirectory: /home/docente.fis
EOF

ldapadd -x -D "cn=admin,$LDAP_BASE" -w "$ADMIN_PASS" -f /tmp/init.ldif 2>/dev/null
rm -f /tmp/init.ldif

# ============================================================================
# RESUMEN
# ============================================================================
echo ""
echo "========================================================================"
echo "INSTALACIÓN COMPLETADA"
echo "========================================================================"
echo "Servicios: DNS (53), NTP (123), Kerberos (88), LDAP (389)"
echo ""
echo "Verificar:"
echo "  nslookup directorio.fis.epn.edu.ec"
echo "  chronyc tracking"
echo "  kinit labfis  (pass: FISEstudiante2026)"
echo "  ldapsearch -x -b '$LDAP_BASE'"
echo "========================================================================"
