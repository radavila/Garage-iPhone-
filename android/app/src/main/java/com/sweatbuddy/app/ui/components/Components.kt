package com.sweatbuddy.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.ui.theme.BarlowCondensedFamily
import com.sweatbuddy.app.ui.theme.BarlowFamily
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
internal fun Wordmark(size: Int = 44) {
    Text(
        "SWEAT BUDDY",
        color = SweatColors.primaryText,
        fontSize = size.sp,
        fontFamily = BarlowCondensedFamily,
        fontWeight = FontWeight.ExtraBold,
        letterSpacing = (size * 0.04f).sp,
        modifier = Modifier.testTag("wordmark"),
    )
}

@Composable
internal fun PrimaryButton(title: String, tag: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .background(SweatColors.accent, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 16.dp)
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            title,
            color = Color.White,
            fontFamily = BarlowFamily,
            fontWeight = FontWeight.ExtraBold,
        )
    }
}

@Composable
internal fun GhostButton(title: String, tag: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .border(1.dp, SweatColors.controlBorder, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 16.dp)
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            title,
            color = SweatColors.primaryText,
            fontFamily = BarlowFamily,
            fontWeight = FontWeight.ExtraBold,
        )
    }
}

@Composable
internal fun Field(value: String, placeholder: String, modifier: Modifier = Modifier, onChange: (String) -> Unit) {
    androidx.compose.foundation.text.BasicTextField(
        value = value,
        onValueChange = onChange,
        textStyle = androidx.compose.ui.text.TextStyle(
            color = SweatColors.primaryText,
            fontSize = 14.sp,
            fontFamily = BarlowFamily,
        ),
        modifier = modifier
            .border(1.dp, SweatColors.controlBorder, RoundedCornerShape(10.dp))
            .background(Color.Transparent, RoundedCornerShape(10.dp))
            .padding(10.dp),
        decorationBox = { inner ->
            if (value.isEmpty()) Text(placeholder, color = SweatColors.mutedText, fontSize = 14.sp, fontFamily = BarlowFamily)
            inner()
        },
    )
}
