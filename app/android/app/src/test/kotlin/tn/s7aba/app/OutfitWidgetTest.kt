package tn.s7aba.app

import android.content.Context
import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class OutfitWidgetTest {
    private val context: Context get() = RuntimeEnvironment.getApplication()

    private val plan = OutfitWidget.readPlan(
        """{"rtl":true,"empty":"open me","slots":[
          {"from":1000,"to":2000,"title":"one","mood":"rainy","weather":"rain","weatherText":"Rain","temp":"9","range":"",
           "advice":"coat","wear":[{"id":"coat","text":"Coat"},{"id":"not_known","text":"?"}],"take":[],"source":"INM","updated":"14:20"},
          {"from":2000,"to":3000,"title":"two","mood":"new_mood","weather":"new_weather","temp":"10","wear":[],
           "take":[{"id":"umbrella","text":"Umbrella"}]}]}"""
    )

    private fun draw(now: Long, look: OutfitWidget.Look): View =
        OutfitWidget.render(context, plan, now, look).apply(context, FrameLayout(context))

    private fun View.text(id: Int) = findViewById<TextView>(id).text.toString()

    @Test
    fun picksTheSlotOfTheCurrentTime() {
        assertNull(OutfitWidget.slotAt(plan, 999))
        assertEquals("one", OutfitWidget.slotAt(plan, 1000)!!.getString("title"))
        assertEquals("two", OutfitWidget.slotAt(plan, 2000)!!.getString("title"))
        assertNull(OutfitWidget.slotAt(plan, 3000))
    }

    @Test
    fun drawsEverySize() {
        for (look in OutfitWidget.Look.entries) {
            val v = draw(1500, look)
            assertEquals("one", v.text(R.id.title))
            assertEquals("9", v.text(R.id.temp))
            assertEquals("14:20", v.text(R.id.updated))
            assertEquals(View.LAYOUT_DIRECTION_RTL, v.layoutDirection)
            assertEquals("Coat", v.findViewById<View>(R.id.wear1).contentDescription)
            assertEquals(View.GONE, v.findViewById<View>(R.id.wear2).visibility)
        }
        assertEquals(View.GONE, draw(1500, OutfitWidget.Look.WIDE).findViewById<View>(R.id.take).visibility)
        assertEquals(View.VISIBLE, draw(2500, OutfitWidget.Look.WIDE).findViewById<View>(R.id.take).visibility)
    }

    @Test
    fun oldForecastShowsNoWeather() {
        val v = draw(5000, OutfitWidget.Look.WIDE)
        assertEquals("open me", v.text(R.id.empty_text))
        assertNull(v.findViewById<View>(R.id.temp))
    }

    @Test
    fun missingOrDamagedPlanDoesNotCrash() {
        for (json in listOf(null, "", "{oops", "{}", """{"slots":[1]}""")) {
            val v = OutfitWidget.render(context, OutfitWidget.readPlan(json), 0, OutfitWidget.Look.WIDE).apply(context, FrameLayout(context))
            assertNotNull(v.findViewById<View>(R.id.empty_text))
        }
    }
}
