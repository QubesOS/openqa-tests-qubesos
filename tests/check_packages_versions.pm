# The Qubes OS Project, https://www.qubes-os.org/
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

use base "basetest";
use strict;
use testapi;
use Mojo::File qw(path);
use Mojo::JSON qw(decode_json);

sub run {
    my $mapping = decode_json(path(get_required_var('CASEDIR'), 'utils/github_package_mapping.json')->slurp);
    my (%versions, %packages);

    foreach (split /\n/, path('sut_packages.txt')->slurp) {
        die "the parent job failed to list packages of $1" if /^(\S+): (failed)?$/;
        my ($qube, $name, $version);
        if (/^(\S+): ii\s+(\S+)\s+(?:\d+:)?(\S+)/) {
            ($qube, $name, $version) = ($1, $2, $3);
            # like PackageName in utils/lib/openqa_api.py: drop the Debian revision, or the +suffix of a native package
            $version =~ s/-.*// or $version =~ s/\+.*//;
        } elsif (/^(\S+): (\S+)-([^-\s]+)-[^-\s]+$/) {
            ($qube, $name, $version) = ($1, $2, $3);
        } else {
            next;
        }
        next unless $mapping->{$name};
        # Fedora templates have Fedora's own kernel and xen-libs
        next if $qube ne 'Dom0' and ($name eq 'kernel' or $name eq 'xen-libs');
        my $component = $mapping->{$name};
        $component = $component->[0] if ref($component);
        $versions{$component}{$qube}{$version} = 1;
        $packages{$component}{$name} = 1;
    }
    die "no component found in more than one qube" unless grep { keys %$_ > 1 } values %versions;

    my $mismatches = '';
    foreach my $component (sort keys %versions) {
        my %by_versions;
        foreach my $qube (sort keys %{$versions{$component}}) {
            push @{$by_versions{join(' ', sort keys %{$versions{$component}{$qube}})}}, $qube;
        }
        next if keys %by_versions == 1;
        $mismatches .= "$component (" . join(', ', sort keys %{$packages{$component}}) . "):\n";
        $mismatches .= "  $_: " . join(', ', @{$by_versions{$_}}) . "\n" foreach (sort keys %by_versions);
    }
    if ($mismatches) {
        record_info('versions', $mismatches, result => 'fail');
        die "some components have different versions in different qubes";
    }
}

1;

# vim: set sw=4 et:
