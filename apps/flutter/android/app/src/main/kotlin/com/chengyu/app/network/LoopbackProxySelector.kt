package com.chengyu.app.network

import java.io.IOException
import java.net.Proxy
import java.net.ProxySelector
import java.net.SocketAddress
import java.net.URI

/**
 * 仅让本机回环地址（应用内音频流式网关 `127.0.0.1`）绕过系统代理，
 * 其它所有外部地址继续交给 Android 原系统 ProxySelector 决定直连或代理。
 */
class LoopbackProxySelector private constructor(
    private val delegate: ProxySelector?,
) : ProxySelector() {
    override fun select(uri: URI?): List<Proxy> {
        if (uri != null && isLoopbackHost(uri.host)) return listOf(Proxy.NO_PROXY)
        val selected = try {
            delegate?.select(uri)
        } catch (_: Throwable) {
            null
        }
        return if (selected.isNullOrEmpty()) listOf(Proxy.NO_PROXY) else selected
    }

    override fun connectFailed(uri: URI?, sa: SocketAddress?, ioe: IOException?) {
        try {
            delegate?.connectFailed(uri, sa, ioe)
        } catch (_: Throwable) {
            // 委托失败不影响本机回环流量
        }
    }

    companion object {
        fun install() {
            val current = try {
                ProxySelector.getDefault()
            } catch (_: Throwable) {
                null
            }
            if (current is LoopbackProxySelector) return
            try {
                ProxySelector.setDefault(LoopbackProxySelector(current))
            } catch (_: Throwable) {
                // 系统不允许替换时保持原 ProxySelector
            }
        }
    }
}

private fun isLoopbackHost(raw: String?): Boolean {
    val host = raw?.trim()?.lowercase()?.trim('[', ']') ?: return false
    return host == "localhost" ||
        host == "127.0.0.1" ||
        host == "::1" ||
        host == "0:0:0:0:0:0:0:1"
}