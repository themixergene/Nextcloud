#!/usr/bin/env bash
# =============================================================================
# Nom : 02-mount-data-disk.sh
# Rôle : Partitionne, formate et monte le disque de données sur /var/nextcloud_data
# Prérequis : 04-attach-data-disk.sh exécuté, disque attaché à la VM
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Montage du disque de données"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

MOUNT_POINT="${DATA_MOUNT_POINT:-/var/nextcloud_data}"

# --- Détecter le disque non partitionné ---
log_info "Détection du disque de données (non partitionné)..."

# Azure attache les disques de données comme /dev/sdc (après sda=OS, sdb=tmp)
# On cherche le disque sans partition ni système de fichiers
DISK=""
for dev in /dev/sd{b,c,d,e,f}; do
  if [[ -b "$dev" ]]; then
    # Vérifier si pas encore partitionné/formaté
    if ! lsblk -no FSTYPE "$dev" 2>/dev/null | grep -qE 'ext4|xfs|ntfs|fat'; then
      # Vérifier qu'il n'est pas monté
      if ! mount | grep -q "$dev"; then
        size=$(lsblk -no SIZE "$dev" 2>/dev/null || echo "?")
        log_info "Candidat trouvé : $dev (taille : $size)"
        DISK="$dev"
        break
      fi
    fi
  fi
done

if [[ -z "$DISK" ]]; then
  # Vérifier si le montage existe déjà (idempotence)
  if mount | grep -q "$MOUNT_POINT"; then
    log_warn "Le point de montage '$MOUNT_POINT' est déjà monté — aucune action."
    df -h "$MOUNT_POINT"
    exit 0
  fi
  log_error "Aucun disque non formaté trouvé. Vérifiez que le disque est bien attaché."
  log_error "Disques disponibles :"
  lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINT
  exit 1
fi

log_info "Disque sélectionné : $DISK"

# --- Partitionnement GPT ---
log_info "Création de la partition GPT sur $DISK..."
apt-get install -y -qq parted
parted "$DISK" --script mklabel gpt
parted "$DISK" --script mkpart primary ext4 0% 100%
partprobe "$DISK"
sleep 2  # Attendre que le kernel reconnaisse la partition

PARTITION="${DISK}1"
log_success "Partition créée : $PARTITION"

# --- Formatage ext4 ---
log_info "Formatage de $PARTITION en ext4 (label: nextcloud-data)..."
mkfs.ext4 -L "nextcloud-data" -F "$PARTITION"
log_success "Formatage terminé."

# --- Récupération de l'UUID ---
UUID=$(blkid -s UUID -o value "$PARTITION")
log_info "UUID : $UUID"

# --- Création du point de montage ---
log_info "Création du point de montage '$MOUNT_POINT'..."
mkdir -p "$MOUNT_POINT"

# --- Ajout dans /etc/fstab (idempotent) ---
FSTAB_ENTRY="UUID=$UUID  $MOUNT_POINT  ext4  defaults,noatime,nodiratime  0  2"
if grep -q "UUID=$UUID" /etc/fstab; then
  log_warn "Entrée fstab déjà présente — non modifiée."
else
  log_info "Ajout dans /etc/fstab..."
  echo "" >> /etc/fstab
  echo "# Disque de données Nextcloud" >> /etc/fstab
  echo "$FSTAB_ENTRY" >> /etc/fstab
  log_success "Entrée fstab ajoutée."
fi

# --- Montage ---
log_info "Montage du disque..."
mount -a
log_success "Disque monté sur '$MOUNT_POINT'."

# --- Permissions ---
chown -R www-data:www-data "$MOUNT_POINT" || true
chmod 750 "$MOUNT_POINT"

# --- Vérification ---
log_info "État du montage :"
df -h "$MOUNT_POINT"
log_success "Disque de données opérationnel sur $MOUNT_POINT"
