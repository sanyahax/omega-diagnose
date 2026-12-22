package de.omegadiag.android

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathBuilder
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.unit.dp

/** The few symbols the app needs, drawn here so no icon library has to be bundled. */
object AppIcons {
    private fun icon(name: String, block: ImageVector.Builder.() -> Unit): ImageVector =
        ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).apply(block).build()

    private fun ImageVector.Builder.stroke(width: Float = 2f, block: PathBuilder.() -> Unit) =
        path(stroke = SolidColor(Color.White), strokeLineWidth = width, strokeLineCap = StrokeCap.Round,
             strokeLineJoin = StrokeJoin.Round, pathBuilder = block)

    private fun ImageVector.Builder.fill(block: PathBuilder.() -> Unit) =
        path(fill = SolidColor(Color.White), pathFillType = PathFillType.EvenOdd, pathBuilder = block)

    private fun PathBuilder.circle(cx: Float, cy: Float, r: Float) {
        moveTo(cx - r, cy)
        arcTo(r, r, 0f, true, true, cx + r, cy)
        arcTo(r, r, 0f, true, true, cx - r, cy)
        close()
    }

    val Gauge: ImageVector by lazy {
        icon("Gauge") {
            stroke { moveTo(3.5f, 17f); arcTo(8.5f, 8.5f, 0f, true, true, 20.5f, 17f) }
            stroke { moveTo(12f, 14.5f); lineTo(16f, 9f) }
            fill { circle(12f, 14.5f, 1.6f) }
        }
    }

    val Sliders: ImageVector by lazy {
        icon("Sliders") {
            stroke { moveTo(4f, 6f); lineTo(20f, 6f) }
            stroke { moveTo(4f, 12f); lineTo(20f, 12f) }
            stroke { moveTo(4f, 18f); lineTo(20f, 18f) }
            fill { circle(9f, 6f, 2.6f) }
            fill { circle(15.5f, 12f, 2.6f) }
            fill { circle(8f, 18f, 2.6f) }
        }
    }

    val Triangle: ImageVector by lazy {
        icon("Triangle") {
            stroke { moveTo(12f, 4f); lineTo(21f, 19.5f); lineTo(3f, 19.5f); close() }
            stroke { moveTo(12f, 10f); lineTo(12f, 14f) }
            fill { circle(12f, 16.8f, 1.1f) }
        }
    }

    val TriangleFilled: ImageVector by lazy {
        icon("TriangleFilled") {
            fill {
                moveTo(12f, 3f); lineTo(22f, 20.5f); lineTo(2f, 20.5f); close()
                moveTo(11f, 9.5f); lineTo(13f, 9.5f); lineTo(13f, 15f); lineTo(11f, 15f); close()
                circle(12f, 17.5f, 1.1f)
            }
        }
    }

    val Lines: ImageVector by lazy {
        icon("Lines") {
            stroke { moveTo(4f, 6f); lineTo(20f, 6f) }
            stroke { moveTo(4f, 12f); lineTo(15f, 12f) }
            stroke { moveTo(4f, 18f); lineTo(18f, 18f) }
        }
    }

    val CheckFilled: ImageVector by lazy {
        icon("CheckFilled") {
            fill { circle(12f, 12f, 10f) }
            path(stroke = SolidColor(Color.Black), strokeLineWidth = 2.2f, strokeLineCap = StrokeCap.Round,
                 strokeLineJoin = StrokeJoin.Round) { moveTo(7.5f, 12.3f); lineTo(10.7f, 15.5f); lineTo(16.5f, 9f) }
        }
    }

    val Check: ImageVector by lazy {
        icon("Check") {
            stroke { circle(12f, 12f, 9f) }
            stroke { moveTo(8f, 12.3f); lineTo(11f, 15.2f); lineTo(16f, 9.3f) }
        }
    }

    val Hourglass: ImageVector by lazy {
        icon("Hourglass") {
            stroke { moveTo(7f, 3.5f); lineTo(17f, 3.5f); lineTo(17f, 7f); lineTo(12f, 12f); lineTo(7f, 7f); close() }
            stroke { moveTo(7f, 20.5f); lineTo(17f, 20.5f); lineTo(17f, 17f); lineTo(12f, 12f); lineTo(7f, 17f); close() }
        }
    }

    val Unplugged: ImageVector by lazy {
        icon("Unplugged") {
            stroke { moveTo(8f, 3f); lineTo(8f, 7f) }
            stroke { moveTo(16f, 3f); lineTo(16f, 7f) }
            stroke { moveTo(6f, 7f); lineTo(18f, 7f); lineTo(18f, 11f); arcTo(6f, 6f, 0f, false, true, 6f, 11f); close() }
            stroke { moveTo(12f, 17f); lineTo(12f, 21f) }
            stroke { moveTo(3.5f, 3.5f); lineTo(20.5f, 20.5f) }
        }
    }
}
