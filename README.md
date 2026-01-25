# Servicio Integrado de Directorio y Autenticación
  
**Autor:** Flores Daniel

## Descripción

Sistema integrado de directorio y autenticación centralizada para la FIS-EPN, implementando DNS, NTP, Kerberos y LDAP.

## Arquitectura

```
┌──────────────────────────────────────┐
│     SERVIDOR (Fedora Server)         │
├──────────┬─────────┬────────┬────────┤
│ DNS (53) │NTP (123)│KDC (88)│LDAP(389)│
└──────────┴─────────┴────────┴────────┘
              ▲
              │ Red Local
              ▼
┌──────────────────────────────────────┐
│     CLIENTE (WSL/Linux)              │
│     Autenticación centralizada       │
└──────────────────────────────────────┘
```

## Servicios

| Servicio | Puerto | Función |
|----------|--------|---------|
| DNS | 53 | Resolución de nombres fis.epn.edu.ec |
| NTP | 123 | Sincronización de tiempo (Ecuador UTC-5) |
| Kerberos | 88 | Autenticación centralizada |
| LDAP | 389 | Directorio de usuarios |

## Usuarios del sistema

| Usuario | Contraseña | Email |
|---------|------------|-------|
| labfis | FISEstudiante2026 | labfis@epn.edu.ec |
| docente.fis | FISProfesor2026 | docente.fis@epn.edu.ec |

---

## Instalación del Servidor (Fedora)

### Requisitos
- Fedora Server 40+ 
- Acceso root
- Adaptador de red en modo **Puente**

### Pasos

```bash
# 1. Copiar el script al servidor
scp FloresD-Proyecto2.sh root@<IP_SERVIDOR>:/root/

# 2. Conectar al servidor
ssh root@<IP_SERVIDOR>

# 3. Ejecutar instalación
chmod +x FloresD-Proyecto2.sh
./FloresD-Proyecto2.sh

# 4. Verificar IP asignada
ip addr
```

### Verificación en servidor

```bash
nslookup directorio.fis.epn.edu.ec
chronyc tracking
kinit labfis
ldapsearch -x -b 'dc=fis,dc=epn,dc=edu,dc=ec'
```

---

## Configuración del Cliente (Ubuntu/WSL)

### Instalación de paquetes

```bash
sudo apt update
sudo apt install -y krb5-user ldap-utils dnsutils
```

Durante la instalación de krb5-user ingresar:
- Default realm: `FIS.EPN.EDU.EC`
- KDC: `<IP_SERVIDOR>`
- Admin server: `<IP_SERVIDOR>`

### Configurar DNS

```bash
echo "nameserver <IP_SERVIDOR>" | sudo tee /etc/resolv.conf
```

### Configurar Kerberos

```bash
sudo tee /etc/krb5.conf << 'EOF'
[libdefaults]
 default_realm = FIS.EPN.EDU.EC

[realms]
 FIS.EPN.EDU.EC = {
  kdc = <IP_SERVIDOR>
  admin_server = <IP_SERVIDOR>
 }

[domain_realm]
 .fis.epn.edu.ec = FIS.EPN.EDU.EC
EOF
```

> **Nota:** Reemplazar `<IP_SERVIDOR>` por la IP real del servidor (ej: 192.168.1.2)

### Verificación en cliente

```bash
# DNS
nslookup directorio.fis.epn.edu.ec

# LDAP
ldapsearch -x -H ldap://<IP_SERVIDOR> -b 'dc=fis,dc=epn,dc=edu,dc=ec'

# Kerberos
kinit labfis
# Contraseña: FISEstudiante2026
klist
```

---

## Evidencias

Las capturas de funcionamiento se encuentran en la carpeta `evidencias/`:

- `01-instalacion.png` - Instalación exitosa en servidor
- `02-dns-cliente.png` - Resolución DNS desde cliente
- `03-ldap-cliente.png` - Consulta LDAP desde cliente
- `04-kerberos-cliente.png` - Autenticación Kerberos desde cliente
