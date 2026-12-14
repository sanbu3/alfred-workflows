use strict;
use warnings;

local $/;
my $doi = <STDIN> // '';
$doi =~ s/\A\s+|\s+\z//g;

if ($doi =~ s{\Ahttps?://(?:dx\.)?doi\.org/}{}i) {
    exit if $doi =~ /[?#]|%(?![0-9a-f]{2})/i;
    $doi =~ s/%([0-9a-f]{2})/chr(hex($1))/eig;
} else {
    $doi =~ s/\Adoi:\s*//i;
}

exit unless $doi =~ m{\A10\.[0-9]{4,9}(?:\.[0-9]+)*/[-._;()/:A-Z0-9]+\z}i
         || $doi =~ m{\A10\.1002/[-._;()/:A-Z0-9<>]+\z}i
         || $doi =~ m{\A10\.1207/[A-Z0-9]+&[0-9]+_[0-9]+\z}i;
exit unless $doi =~ m{/.*[A-Z0-9]}i;
exit if $doi =~ m{(?:/|^)\.{1,2}(?:/|$)};

$doi =~ s{([^A-Za-z0-9._~/-])}{sprintf '%%%02X', ord $1}eg;
print "https://doi.org/$doi\n";
