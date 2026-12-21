package OpenXPKI::Server::Workflow::Activity::Homelab::Receipt;
use OpenXPKI -base => 'OpenXPKI::Server::Workflow::Activity';
use OpenXPKI::Server::Context qw( CTX );
use IO::Select;
use IO::Socket::UNIX;
use JSON::PP;
use Socket qw(SOCK_STREAM sockaddr_un);
use Time::HiRes qw(clock_gettime CLOCK_MONOTONIC);

# A separate workflow action ensures that NICE and the owner outbox have
# committed. Only the issuer-local service can qualify and release that row.
my %operation = (
    certificate_signing_request_v2    => 'issuer.issue',
    certificate_revocation_request_v2 => 'issuer.revoke',
);

sub execute {
    my ($self, $workflow) = @_;
    my $confirmed = eval {
        my $kind = $operation{$workflow->type};
        my $realm = CTX('session')->data->pki_realm;
        my $id = $workflow->id;
        my $identifier = $workflow->context->param('cert_identifier');
        die unless $workflow->state eq 'CHECK_RECEIPT' && defined $kind && $self->param('kind') eq $kind;
        die unless defined $realm && !ref($realm) && $realm =~ /\A[a-z][a-z0-9-]{1,62}\z/;
        die unless defined $id && !ref($id) && $id =~ /\A[1-9][0-9]{0,19}\z/;
        die unless defined $identifier && !ref($identifier) && length($identifier) <= 64
                && $identifier =~ /\A[A-Za-z0-9_-]+={0,2}\z/;

        my $line = JSON::PP->new->canonical->ascii->encode({
            kind => $kind, realm => "$realm", workflow => "$id", identifier => "$identifier",
        }) . "\n";
        _confirmed($line);
    };
    # Never disclose the request, retry the signer, or turn a broken socket
    # into a workflow success. OpenXPKI pause throws to suspend this activity.
    unless ($confirmed) {
        $self->pause('Issuer receipt pending');
        die "Issuer receipt pending\n";
    }
    return 1;
}

sub _confirmed {
    my ($line) = @_;
    my $deadline = clock_gettime(CLOCK_MONOTONIC) + 30;
    my $socket = IO::Socket::UNIX->new(Type => SOCK_STREAM) or return;
    $socket->blocking(0);
    connect($socket, sockaddr_un('/run/homelab-issuer/receipt.sock')) or return;
    local $SIG{PIPE} = 'IGNORE';
    my $sent = syswrite($socket, $line);
    return unless defined $sent && $sent == length($line);
    shutdown($socket, 1) or return;

    my $reader = IO::Select->new($socket);
    my $reply = '';
    while (length($reply) <= length("confirmed\n")) {
        my $remaining = $deadline - clock_gettime(CLOCK_MONOTONIC);
        return unless $remaining > 0 && $reader->can_read($remaining);
        my $read = sysread($socket, my $chunk, 11);
        return unless defined $read;
        return $reply eq "confirmed\n" if $read == 0;
        $reply .= $chunk;
    }
    return;
}

1;
