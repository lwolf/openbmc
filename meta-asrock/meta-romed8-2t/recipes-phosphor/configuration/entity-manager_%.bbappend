FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI += "file://romed8-2t.json"

# The board configuration is not upstream yet.
do_install:append() {
    install -d ${D}${datadir}/${BPN}/configurations
    install -m 0644 ${UNPACKDIR}/romed8-2t.json \
        ${D}${datadir}/${BPN}/configurations/
}
