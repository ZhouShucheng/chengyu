package com.chengyu.app.channels

import android.content.Context
import android.net.ConnectivityManager
import android.net.ProxyInfo
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.ProxySelector
import java.net.URI

/**
 * `chengyu/network_proxy`：把 Android 系统当前对目标地址的代理选择交给 Dart。
 *
 * 不自行决定直连或代理：优先读取当前活动网络的 LinkProperties 系统代理，
 * 没有可用结果时再询问系统默认 ProxySelector。返回 PAC 规则字符串
 * `DIRECT` 或 `PROXY host:port`。
 */
class NetworkProxyChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            METHOD_RESOLVE_PROXY -> {
                val raw = call.argument<String>("url")
                val uri = try {
                    raw?.let { URI(it) }
                } catch (_: Exception) {
                    null
                }
                val scheme = uri?.scheme?.lowercase()
                if (uri == null || (scheme != "http" && scheme != "https") || uri.host.isNullOrEmpty()) {
                    result.error("INVALID_URL", "Only http(s) URLs are supported", null)
                    return
                }
                result.success(resolveProxy(uri))
            }
            else -> result.notImplemented()
        }
    }

    private fun resolveProxy(uri: URI): String {
        val host = uri.host ?: return RULE_DIRECT
        val activeProxy = activeProxyInfo()
        if (activeProxy != null) {
            val proxyHost = activeProxy.host
            val proxyPort = activeProxy.port
            if (!proxyHost.isNullOrBlank() && proxyPort > 0) {
                if (isExcluded(host, activeProxy.exclusionList)) return RULE_DIRECT
                return formatHttpProxy(proxyHost, proxyPort)
            }
        }
        val proxies = try {
            ProxySelector.getDefault()?.select(uri)
        } catch (_: Throwable) {
            null
        }
        if (proxies != null) {
            for (proxy in proxies) {
                if (proxy.type() == Proxy.Type.HTTP) {
                    val address = proxy.address()
                    if (address is InetSocketAddress) {
                        val proxyHost = address.hostString
                        if (!proxyHost.isNullOrBlank() && address.port > 0) {
                            return formatHttpProxy(proxyHost, address.port)
                        }
                    }
                }
            }
        }
        return RULE_DIRECT
    }

    private fun activeProxyInfo(): ProxyInfo? {
        val manager = (context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager)
            ?: return null
        return try {
            val network = manager.activeNetwork ?: return null
            manager.getLinkProperties(network)?.httpProxy
        } catch (_: SecurityException) {
            null
        } catch (_: Throwable) {
            null
        }
    }

    private fun isExcluded(host: String, exclusions: Array<String>?): Boolean {
        if (exclusions.isNullOrEmpty()) return false
        val normalizedHost = host.lowercase().trimEnd('.')
        for (raw in exclusions) {
            val pattern = raw.trim().lowercase()
            if (pattern.isEmpty()) continue
            if (pattern == "*") return true
            if (pattern == "<local>") {
                if (!normalizedHost.contains('.')) return true
                continue
            }
            val suffix = when {
                pattern.startsWith("*.") -> pattern.substring(2)
                pattern.startsWith(".") -> pattern.substring(1)
                else -> pattern
            }
            if (suffix.isEmpty()) continue
            if (normalizedHost == suffix || normalizedHost.endsWith(".$suffix")) return true
        }
        return false
    }

    private fun formatHttpProxy(host: String, port: Int): String {
        val normalized = host.trim().trim('[', ']')
        return if (normalized.contains(':')) {
            "PROXY [$normalized]:$port"
        } else {
            "PROXY $normalized:$port"
        }
    }

    companion object {
        const val CHANNEL = "chengyu/network_proxy"
        const val METHOD_RESOLVE_PROXY = "resolveProxy"
        private const val RULE_DIRECT = "DIRECT"
    }
}
