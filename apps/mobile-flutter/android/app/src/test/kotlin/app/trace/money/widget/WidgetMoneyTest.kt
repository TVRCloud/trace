package app.trace.money.widget

import org.junit.Assert.assertEquals
import org.junit.Test


class WidgetMoneyTest {
    @Test fun rupeesGroupInLakhs() {
        assertEquals("₹0.00", WidgetMoney.format(0, "INR"))
        assertEquals("₹0.05", WidgetMoney.format(5, "INR"))
        assertEquals("₹999.99", WidgetMoney.format(99_999, "INR"))
        assertEquals("₹1,000.00", WidgetMoney.format(100_000, "INR"))
        assertEquals("₹1,25,050.50", WidgetMoney.format(12_505_050, "INR"))
        assertEquals("₹12,34,56,789.00", WidgetMoney.format(1_234_567_8900, "INR"))
    }

    @Test fun negativeKeepsTheSignInFrontOfTheCurrencySign() {
        assertEquals("-₹250.00", WidgetMoney.format(-25_000, "INR"))
        assertEquals("-$25.00", WidgetMoney.format(-2_500, "USD"))
    }

    @Test fun otherCurrenciesGroupByThousands() {
        assertEquals("$1,250.50", WidgetMoney.format(125_050, "USD"))
        assertEquals("€1,234,567.89", WidgetMoney.format(123_456_789, "eur"))
        assertEquals("XYZ 5.00", WidgetMoney.format(500, "XYZ"))
    }

    @Test fun zeroDecimalCurrenciesShowWholeUnits() {
        assertEquals("¥1,500", WidgetMoney.format(1_500, "JPY", 0))
        assertEquals("¥0", WidgetMoney.format(0, "JPY", 0))
        assertEquals("-₩12,345", WidgetMoney.format(-12_345, "KRW", 0))
        assertEquals("₫1,234,567", WidgetMoney.format(1_234_567, "VND", 0))
    }

    @Test fun threeDecimalCurrenciesShowThousandths() {
        assertEquals("KWD 0.500", WidgetMoney.format(500, "KWD", 3))
        assertEquals("KWD 1,250.505", WidgetMoney.format(1_250_505, "KWD", 3))
        assertEquals("-BHD 0.005", WidgetMoney.format(-5, "BHD", 3))
    }

    @Test fun rupeesKeepLakhsOnlyWithTwoDecimals() {
        assertEquals("₹1,25,050.50", WidgetMoney.format(12_505_050, "INR", 2))
        assertEquals("₹125,050", WidgetMoney.format(125_050, "INR", 0))
    }

    @Test fun extremeAmountsDoNotThrow() {
        assertEquals(true, WidgetMoney.format(Long.MIN_VALUE, "INR").startsWith("-₹"))
        assertEquals(true, WidgetMoney.format(Long.MAX_VALUE, "USD").startsWith("$"))
    }
}
