include $(TOPDIR)/rules.mk

PKG_NAME:=drbd-utils
PKG_VERSION:=9.22.0
PKG_RELEASE:=1
PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://pkg.linbit.com/downloads/drbd/utils/
PKG_HASH:=75070ca305e82611df9e5f31af210700e93cf7802cbd25f4edad97d75373ed0b
PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=COPYING
PKG_BUILD_PARALLEL:=0

include $(INCLUDE_DIR)/package.mk

define Package/drbd-utils
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=DRBD userspace tools with Linux 8.4 support
  URL:=https://www.linbit.com/
  DEPENDS:=+libc
endef

define Package/drbd-utils/description
  DRBD administration and metadata tools with the Linux 8.4 backend.
  No kernel module, init service, automatic activation or persistent-state mount.
  Requires the normal OpenWrt base shell and module tools for kernel operations.
endef

CONFIGURE_ARGS += \
	--sbindir=/sbin \
	--with-distro=generic \
	--with-84support --without-83support \
	--without-udev --without-xen --without-pacemaker --without-heartbeat \
	--without-rgmanager --without-bashcompletion --without-manual --without-drbdmon \
	--with-initscripttype=none --with-systemdunitdir=no

CONFIGURE_VARS += PKG_CONFIG=/usr/bin/false

MAKE_VARS += \
	WANT_DRBD_REPRODUCIBLE_BUILD=1 \
	SOURCE_DATE_EPOCH="$(PKG_SOURCE_DATE_EPOCH)"

define Build/Compile
	$(call Build/Compile/Default,tools)
endef

define Package/drbd-utils/conffiles
/etc/drbd.conf
/etc/drbd.d/global_common.conf
endef

define Package/drbd-utils/install
	$(INSTALL_DIR) $(1)/sbin $(1)/lib/drbd
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/user/v9/drbdadm $(1)/sbin/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/user/v9/drbdsetup $(1)/sbin/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/user/v9/drbdmeta $(1)/sbin/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/user/v84/drbdadm-84 $(1)/lib/drbd/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/user/v84/drbdsetup-84 $(1)/lib/drbd/
	$(INSTALL_DIR) $(1)/etc/drbd.d
	$(INSTALL_DATA) ./files/drbd.conf $(1)/etc/drbd.conf
	$(INSTALL_DATA) ./files/global_common.conf $(1)/etc/drbd.d/global_common.conf
	$(INSTALL_DIR) $(1)/usr/share/licenses/drbd-utils
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/COPYING $(1)/usr/share/licenses/drbd-utils/COPYING
endef

$(eval $(call BuildPackage,drbd-utils))
