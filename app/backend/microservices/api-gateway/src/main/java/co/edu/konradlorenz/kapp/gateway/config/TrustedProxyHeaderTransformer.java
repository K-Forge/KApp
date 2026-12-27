package co.edu.konradlorenz.kapp.gateway.config;

import io.netty.handler.ipfilter.IpFilterRuleType;
import io.netty.handler.ipfilter.IpSubnetFilterRule;
import io.netty.util.NetUtil;
import org.springframework.http.server.reactive.ServerHttpRequest;
import org.springframework.web.server.adapter.ForwardedHeaderTransformer;

import java.net.InetSocketAddress;
import java.util.ArrayList;
import java.util.List;

/**
 * Spring's transformer, applied to requests from a trusted proxy and only there.
 *
 * <p>A proxy appends the address it saw to whatever {@code X-Forwarded-For} arrived, so the list is read from
 * the right: the caller is the last address that is not itself a trusted proxy. Spring reads the first one,
 * which is the one a caller can write. {@code Forwarded} is dropped even from a trusted proxy: ours do not
 * write it, they would pass on the caller's, and Spring prefers it to {@code X-Forwarded-*}.
 */
class TrustedProxyHeaderTransformer extends ForwardedHeaderTransformer {

    private static final String FORWARDED = "Forwarded";
    private static final String FORWARDED_FOR = "X-Forwarded-For";

    private final List<IpSubnetFilterRule> trusted;
    private final ForwardedHeaderTransformer drop = new ForwardedHeaderTransformer();

    TrustedProxyHeaderTransformer(List<String> proxies) {
        this.trusted = proxies.stream().map(String::trim).filter(p -> !p.isEmpty())
                .map(TrustedProxyHeaderTransformer::rule).toList();
        drop.setRemoveOnly(true);
    }

    /** An address or a CIDR block. A host name is refused: what it resolves to is not ours to say. */
    private static IpSubnetFilterRule rule(String proxy) {
        String[] parts = proxy.split("/", 2);
        byte[] address = NetUtil.createByteArrayFromIpAddressString(parts[0]);
        if (address == null) {
            throw new IllegalArgumentException("kapp.trusted-proxies takes IP addresses and CIDR blocks: " + proxy);
        }
        int bits = parts.length == 2 ? Integer.parseInt(parts[1]) : address.length * 8;
        return new IpSubnetFilterRule(parts[0], bits, IpFilterRuleType.ACCEPT);
    }

    @Override
    public ServerHttpRequest apply(ServerHttpRequest request) {
        InetSocketAddress peer = request.getRemoteAddress();
        if (peer == null || !isTrusted(peer)) {
            return drop.apply(request);
        }
        String client = client(request.getHeaders().getOrEmpty(FORWARDED_FOR));
        return super.apply(request.mutate().headers(headers -> {
            headers.remove(FORWARDED);
            if (client == null) {
                headers.remove(FORWARDED_FOR);
            } else {
                headers.set(FORWARDED_FOR, client);
            }
        }).build());
    }

    private String client(List<String> headers) {
        List<String> chain = new ArrayList<>();
        headers.forEach(header -> {
            for (String entry : header.split(",")) {
                if (!entry.isBlank()) {
                    chain.add(entry.trim());
                }
            }
        });
        for (int i = chain.size() - 1; i >= 0; i--) {
            byte[] address = NetUtil.createByteArrayFromIpAddressString(chain.get(i));
            if (address == null || !isTrusted(new InetSocketAddress(chain.get(i), 0))) {
                return chain.get(i);
            }
        }
        return chain.isEmpty() ? null : chain.get(0);
    }

    private boolean isTrusted(InetSocketAddress address) {
        return address.getAddress() != null && trusted.stream().anyMatch(rule -> rule.matches(address));
    }
}
