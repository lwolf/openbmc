FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI += " \
    file://power-config-host0.json \
    "

# Requesting the button GPIOs turns off the hardware passthrough of port D
# (SCU70 bit 21, SCU8C), so copy the front panel buttons to the host here.
EXTRA_OEMESON:append = " \
    -Dbutton-passthrough=enabled \
    "

do_install:append() {
    install -d  ${D}/${datadir}/${BPN}
    install -m 0644 ${UNPACKDIR}/power-config-host0.json ${D}/${datadir}/${BPN}
}
