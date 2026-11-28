package com.ioo.watchnote.plugin

/**
 * 插件诊断日志（0.4.6 / 4.1.36 起）。
 *
 * 为什么要有它：插件出错以前只弹一句 toast，然后记在内存里，用 adb 在电脑上
 * 看 logcat 是**一片空白**——开发者根本不知道自己哪里写错了。这个门面把插件
 * 相关的每一处异常都收进一条统一格式的日志：
 *
 *     [com.example.testui] 按钮 testui:open: java.lang.NullPointerException: ...
 *         at com.example.testui.TestUiPlugin.onAction(TestUiPlugin.java:120)
 *
 * 真机上 AppRoot 把 sink 接到 android.util.Log（logcat tag = WristPlugin），
 * 电脑上 adb logcat -s WristPlugin 就能看见。自测（纯 JVM）不接 sink，
 * 只留 recent 里的环形缓冲，不会因为 android.util.Log 未 mock 而炸。
 *
 * 这里刻意不 import 任何 android/compose 东西，保持自测可跑。
 */
object PluginLog {

    /** 真机接到 android.util.Log；为空时只进内存缓冲。 */
    var sink: ((String) -> Unit)? = null

    private const val MAX_RECENT = 60

    private val ring = ArrayDeque<String>(MAX_RECENT)

    /** 最近若干条（新的在后），给诊断页显示，也让自测能断言。 */
    val recent: List<String>
        get() = synchronized(ring) { ring.toList() }

    fun clear() {
        synchronized(ring) { ring.clear() }
    }

    /** 一条错误。where 写清「哪一步 + 哪个 id」，throwable 可以不给。 */
    fun error(pluginId: String, where: String, throwable: Throwable? = null) {
        val head = StringBuilder()
        head.append('[').append(pluginId.ifEmpty { "?" }).append("] ").append(where)
        if (throwable != null) {
            head.append(": ").append(throwable.javaClass.name)
            val message = throwable.message
            if (!message.isNullOrBlank()) head.append(": ").append(message)
        }
        emit(head.toString())
        if (throwable != null) {
            // 只要前 10 帧，够定位到插件自己的类；再深就是框架帧了
            throwable.stackTrace.take(10).forEach { frame -> emit("    at " + frame) }
        }
    }

    /** 一条警告（没抛异常但不对劲：被拦截、降级、超上限）。 */
    fun warn(pluginId: String, where: String, detail: String? = null) {
        val line = StringBuilder()
        line.append('[').append(pluginId.ifEmpty { "?" }).append("] ").append(where)
        if (!detail.isNullOrBlank()) line.append(": ").append(detail)
        emit(line.toString())
    }

    private fun emit(line: String) {
        val safe = line.take(1000)
        synchronized(ring) {
            ring.addLast(safe)
            while (ring.size > MAX_RECENT) ring.removeFirst()
        }
        // sink 本身炸了也不能影响插件调用方
        runCatching { sink?.invoke(safe) }
    }
}
