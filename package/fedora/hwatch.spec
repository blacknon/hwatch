Name:           hwatch
Version:        0.4.3
Release:        2%{?dist}
Summary:        Modern watch replacement with history and diff views
URL:            https://github.com/blacknon/hwatch

# Output of %%{cargo_license_summary -a}
# (Apache-2.0 OR MIT) AND BSD-3-Clause
# (MIT OR Apache-2.0) AND Unicode-DFS-2016
# 0BSD OR MIT OR Apache-2.0
# Apache-2.0
# Apache-2.0 OR BSL-1.0
# Apache-2.0 OR MIT
# Apache-2.0 WITH LLVM-exception OR Apache-2.0 OR MIT
# ISC
# MIT
# MIT OR Zlib OR Apache-2.0
# Unlicense OR MIT
# Zlib
License:        %{shrink:
                MIT AND
                Apache-2.0 AND
                ISC AND
                BSD-3-Clause AND
                Unicode-DFS-2016 AND
                Zlib AND
                (Apache-2.0 OR MIT) AND
                (Apache-2.0 OR BSL-1.0) AND
                (Apache-2.0 WITH LLVM-exception OR Apache-2.0 OR MIT) AND
                (MIT OR Zlib OR Apache-2.0) AND
                (Unlicense OR MIT) AND
                (0BSD OR MIT OR Apache-2.0)
                }

Source0:        %{url}/archive/%{version}/%{name}-%{version}.tar.gz

%bcond check 1

BuildRequires:  cargo-rpm-macros

%description
hwatch is an interactive terminal application similar to watch.
It records command output over time, lets users inspect history, view
differences between runs, export logs, and optionally trigger follow-up
commands when output changes.

%generate_buildrequires
%cargo_generate_buildrequires -a

%prep
%autosetup -n %{name}-%{version}
%cargo_prep

%build
%cargo_build -a
%{cargo_license_summary -a}
%{cargo_license -a} > LICENSE.dependencies

%install
install -Dpm 0644 man/hwatch.1 \
    -t %{buildroot}%{_mandir}/man1/

install -Dpm 0644 completion/bash/%{name}-completion.bash \
    %{buildroot}%{bash_completions_dir}/%{name}

install -Dpm 0644 completion/fish/%{name}.fish \
    -t %{buildroot}%{fish_completions_dir}/

install -Dpm 0644 completion/zsh/_%{name} \
    -t %{buildroot}%{zsh_completions_dir}/

install -Dpm 0755 target/release/%{name} \
    -t %{buildroot}%{_bindir}/

%check
%if %{with check}
# Skip TTY-sensitive tests because the Fedora build environment does not
# provide a real interactive terminal for them.
%cargo_test -a -- -- --skip test_exec_command_with_force_color_stdout_is_tty --skip test_exec_command_with_force_color_stdin_is_tty
%endif

%files
%license LICENSE LICENSE.dependencies
%doc README.md
%{_bindir}/%{name}
%{_mandir}/man1/%{name}.1*
%{bash_completions_dir}/%{name}
%{fish_completions_dir}/%{name}.fish
%{zsh_completions_dir}/_%{name}

%changelog
* Thu Dec 31 2026 blacknon <blacknon@orebibou.com> - 0.4.3-2
- Use the upstream tag archive and restore the Fedora packaging macros.

* Sun Aug 30 2026 blacknon <blacknon@orebibou.com> - 0.4.3-1
- New upstream release.

* Wed Jun 24 2026 blacknon <blacknon@orebibou.com> - 0.4.2-11
- Use the standard GitHub-generated archive for the upstream tag.

* Sun Jun 21 2026 blacknon <blacknon@orebibou.com> - 0.4.2-10
- Address Fedora package review feedback.

* Fri Jun 05 2026 blacknon <blacknon@orebibou.com> - 0.4.2-9
- Address Fedora package review feedback.

* Fri Jun 05 2026 blacknon <blacknon@orebibou.com> - 0.4.2-8
- Install bash completion under the expected command name.

* Mon Jun 01 2026 blacknon <blacknon@orebibou.com> - 0.4.2-6
- Update the package to follow current Fedora Rust packaging guidance more closely.
- Rewrite the License expression to preserve OR operators for bundled Rust dependencies.
- Generate LICENSE.dependencies explicitly so it is shipped reliably in the package.

* Sat May 30 2026 blacknon <blacknon@orebibou.com> - 0.4.2-4
- Remove unnecessary gcc BuildRequires.
- Replace rust-packaging with cargo-rpm-macros.
- Use plain install instead of %%cargo_install.
- Fix skipped test argument passing in %%check.
- Update the License field for statically linked Rust dependencies.

* Thu May 28 2026 blacknon <blacknon@orebibou.com> - 0.4.2-3
- Align the package with the current Fedora Rust packaging workflow.
- Update the License field for statically linked Rust dependencies.
- Generate test build requirements with cargo macros and use %%cargo_test.
- Remove local monkey-patching of packaged crates and dev-dependency edits.

* Wed Apr 29 2026 blacknon <blacknon@orebibou.com> - 0.4.2-2
- Use a fixed GitHub release asset for Source0 to avoid archive checksum drift.

* Tue Apr 28 2026 blacknon <blacknon@orebibou.com> - 0.4.2-1
- Prepare the package for Fedora review.
* Sat Apr 25 2026 - blacknon - 0.4.1-1
* Sun Apr 19 2026 - blacknon - 0.4.0-1
* Wed Apr 15 2026 - Danie de Jager - 0.3.20-1
* Mon Oct 20 2025 - Danie de Jager - 0.3.19-3
* Sun Jul 13 2025 - Danie de Jager - 0.3.19-2
* Wed Mar 19 2025 - blacknon - 0.3.19-1
 - [FR] add precise interval option #111
 - [FR] Pause/freeze command execution #133
 - Process freeze and terminal corruption on FreeBSD (Fixed in #178) #179
 - [FR] Disable line wrapping #182
* Fri Nov 15 2024 - blacknon - 0.3.18-1
 - fix hwatch 0.3.17 freezes in a narrow terminal  #171
 - fix hwatch 0.3.17 no longer prints blank lines. #172
* Wed Nov 13 2024 - blacknon - 0.3.17-1
 - Bugfix. Fixed the filter keyword not supporting multi-byte characters.
 - Bugfix. Fixed freezes in a narrow terminal when used with `--no-help-banner` (issue #169)
* Sun Nov 10 2024 - blacknon - 0.3.16-1
 - Bugfix an issue where the ESC key was unintentionally triggered during mouse operations on MacOS
 - Enhancement of filter (issue #124)
 - [FR] Ability to load a previously recorded log file for visualization (issue #101)
* Wed May 29 2024 - Danie de Jager - 0.3.15-1
* Mon May 13 2024 Danie de Jager - 0.3.14-2
 - strip binary
 - add bash completion
* Mon May 13 2024 Danie de Jager - 0.3.14-1
 - Initial version
