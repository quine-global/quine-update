# Built by quine-global/app-build (kind noarch): installs straight from the
# checkout, nothing to compile (no %%prep/%%build).

Name:           quine-update
Version:        %{version_}
Release:        %{release_}%{?dist}
Summary:        Quine Linux's System Update, update bar status and rollback
License:        Apache-2.0
URL:            https://forge.in.quineglobal.com/quine-global/quine-update
BuildArch:      noarch
BuildRequires:  systemd-rpm-macros

# quine-update's window: Fedora's PyQt6, on Fedora's Qt, and Kirigami.
Requires:       python3
Requires:       python3-pyqt6
Requires:       kf6-kirigami
# What the scripts drive.
Requires:       bootc
Requires:       rpm-ostree
Requires:       uupd
Requires:       jq
# update-status and update-space-check ask the registry for the newest image
# with it.
Requires:       skopeo
Requires:       kdialog
Requires:       polkit

%description
System Update (quine-update), the one way to update Quine Linux: a Kirigami
window that starts uupd and shows it as it runs. Also update-check, the
status Kickoff's update bar reads; the post-update "Is everything working?"
confirmation and rollback; and the uupd drop-ins that skip rolled-back
images, stop updates that won't fit on the disk and record failures.

%install
# %%license and %%doc read from the build directory, not the checkout.
cp -p %{srcdir}/LICENSE %{srcdir}/README.md .
install -D -m 0755 %{srcdir}/bin/quine-update %{buildroot}%{_bindir}/quine-update
install -D -m 0644 %{srcdir}/qml/Main.qml %{buildroot}%{_datadir}/quine-linux/quine-update/Main.qml
for f in %{srcdir}/libexec/update-*; do
  install -D -m 0755 "$f" %{buildroot}%{_libexecdir}/quine-linux/"${f##*/}"
done
for f in %{srcdir}/systemd/*.service %{srcdir}/systemd/*.timer; do
  install -D -m 0644 "$f" %{buildroot}%{_unitdir}/"${f##*/}"
done
for d in uupd.service.d uupd.timer.d; do
  for f in %{srcdir}/systemd/$d/*.conf; do
    install -D -m 0644 "$f" %{buildroot}%{_unitdir}/$d/"${f##*/}"
  done
done
install -D -m 0644 %{srcdir}/polkit/50-quine-update.rules \
  %{buildroot}%{_datadir}/polkit-1/rules.d/50-quine-update.rules
install -D -m 0644 %{srcdir}/desktop/com.quineglobal.SystemUpdate.desktop \
  %{buildroot}%{_datadir}/applications/com.quineglobal.SystemUpdate.desktop
install -D -m 0644 %{srcdir}/desktop/quine-update-confirm.desktop \
  %{buildroot}%{_sysconfdir}/xdg/autostart/quine-update-confirm.desktop
install -D -m 0644 /dev/stdin %{buildroot}%{_presetdir}/80-quine-update.preset <<'PRESET'
enable quine-update-check.timer
PRESET

%post
%systemd_post quine-update-check.timer

%preun
%systemd_preun quine-update-check.timer

%postun
%systemd_postun quine-update-check.timer

%files
%license LICENSE
%doc README.md
%{_bindir}/quine-update
%dir %{_datadir}/quine-linux
%{_datadir}/quine-linux/quine-update/
%dir %{_libexecdir}/quine-linux
%{_libexecdir}/quine-linux/update-channel
%{_libexecdir}/quine-linux/update-check
%{_libexecdir}/quine-linux/update-confirm
%{_libexecdir}/quine-linux/update-failed
%{_libexecdir}/quine-linux/update-remove-previous
%{_libexecdir}/quine-linux/update-rollback
%{_libexecdir}/quine-linux/update-skip-rejected
%{_libexecdir}/quine-linux/update-space-check
%{_libexecdir}/quine-linux/update-status
%{_unitdir}/quine-update-channel@.service
%{_unitdir}/quine-update-check.service
%{_unitdir}/quine-update-check.timer
%{_unitdir}/quine-update-failed.service
%dir %{_unitdir}/uupd.service.d
%{_unitdir}/uupd.service.d/50-quine-update-check.conf
%{_unitdir}/uupd.service.d/60-quine-graceful.conf
%dir %{_unitdir}/uupd.timer.d
%{_unitdir}/uupd.timer.d/50-quine-on-request.conf
%{_presetdir}/80-quine-update.preset
%{_datadir}/polkit-1/rules.d/50-quine-update.rules
%{_datadir}/applications/com.quineglobal.SystemUpdate.desktop
%config(noreplace) %{_sysconfdir}/xdg/autostart/quine-update-confirm.desktop
