package com.ioo.watchnote

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text

/* ============================================================
   4.1.38：隔壁那扇门（腕笔交流群）
   ============================================================ */

/** 群号：手上这串数字就是门牌，其它地方别再写一遍。 */
internal const val GROUP_ID = "935079115"
internal const val GROUP_NAME = "腕笔（交流群）"

/**
 * 关于 → 隔壁。
 *
 * 手表上没有 QQ，也没有浏览器，所以这页只做三件事：把门牌号码放大、能复制、
 * 说清楚「为什么是一间屋子而不是一个客服窗口」。
 */
@Composable
internal fun GroupPage(onBack: () -> Unit, onCopy: () -> Unit) {
    SubPageFrame(onBack) {
        PageTitle("隔壁", GROUP_NAME + " · " + GROUP_ID)
        Spacer(Modifier.height(8.dp))
        // 群号本身当按钮：整块都能点，不用瞄准右边那几个字
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(squircle(30.dp))
                .background(MaterialTheme.colorScheme.surfaceContainer)
                .clickable { onCopy() }
                .padding(horizontal = 16.dp, vertical = 14.dp),
            contentAlignment = Alignment.Center
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    GROUP_ID,
                    color = MaterialTheme.colorScheme.onSurface,
                    fontSize = 22.sp,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    "QQ 群 · 点一下复制",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 10.sp,
                    modifier = Modifier.padding(top = 2.dp)
                )
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(
            "屏幕亮三秒就暗了，一句话常常说不完。\n" +
                "说不完的，我们放进隔壁这间屋子。\n" +
                "门牌就是上面这串数字：手机 QQ 搜群号，推门就进。",
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 10.5.sp,
            lineHeight = 15.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp)
        )
        Spacer(Modifier.height(10.dp))
        SettingPill("⧉", "复制群号", trailing = GROUP_ID, onClick = onCopy)
        Spacer(Modifier.height(6.dp))
        Text(
            "进群先看公告。报问题带上版本号（详细信息里那串）和复现步骤，两句话就够。",
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 9.5.sp,
            lineHeight = 13.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 4.dp)
        )
    }
}
