%{!?doitstill_version:%global doitstill_version 0.1.0}
%{!?doitstill_release:%global doitstill_release 1}
%global debug_package %{nil}

Name:           doitstill
Summary:        Desktop tasks, notes, and focus sessions
Version:        %{doitstill_version}
Release:        %{doitstill_release}%{?dist}
License:        GPL-3.0-or-later
BuildArch:      x86_64
Requires:       gtk3
Source0:        %{name}-%{version}.tar.gz

%description
DoItStill is a desktop focus app that combines task notes and focus sessions.

%prep
%autosetup -n %{name}-%{version}

%build
# The Flutter Linux release bundle is built before this RPM is assembled.

%install
install -d %{buildroot}%{_libdir}/doitstill
cp -a bundle/. %{buildroot}%{_libdir}/doitstill/
install -Dpm 0644 packaging/doitstill.desktop %{buildroot}%{_datadir}/applications/com.doitstill.desktop
install -Dpm 0644 packaging/doitstill.png %{buildroot}%{_datadir}/pixmaps/doitstill.png
install -d %{buildroot}%{_bindir}
ln -s %{_libdir}/doitstill/do_it_still %{buildroot}%{_bindir}/doitstill

%files
%license LICENSE
%{_bindir}/doitstill
%{_libdir}/doitstill/
%{_datadir}/applications/com.doitstill.desktop
%{_datadir}/pixmaps/doitstill.png