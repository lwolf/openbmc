FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI += "file://fan-failsafe.conf"

# handle-missing-object-paths: without it a CPU temperature that is missing
# from D-Bus is dropped from the fan control loop, and the fans run at the
# minimum duty instead of the failsafe one.
# offline-failsafe: full speed whenever the control loop stops or reloads.
PACKAGECONFIG:append = " handle-missing-object-paths offline-failsafe"

FILES:${PN}:append = " ${systemd_system_unitdir}/phosphor-pid-control.service.d"

do_install:append() {
    install -d ${D}${systemd_system_unitdir}/phosphor-pid-control.service.d
    install -m 0644 ${UNPACKDIR}/fan-failsafe.conf \
        ${D}${systemd_system_unitdir}/phosphor-pid-control.service.d/
}
