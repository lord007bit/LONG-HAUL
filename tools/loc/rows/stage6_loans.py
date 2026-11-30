"""Stage 6: bank loan picker (business screen) and loan rules.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_loans.py
Row: (key, en, context, tone, max_length).
"""
B = "Loan picker button"
C = "Loan picker caption"
ROWS = [
    ("GAR_PAY_ARREARS", "Pay overdue EMI ({amount})", "Garage / business finance button: pay a missed loan instalment now; amount is money. Three missed instalments and the bank takes the truck.", "urgent", 36),
    ("ERR_FLEET_NO_ARREARS", "Nothing is overdue on this loan.", "Error toast: Pay overdue EMI pressed with no missed instalment", "neutral", 60),
    ("BIZ_LOAN_OPEN", "Take a loan…", "Business screen finance tab: opens the loan picker", "neutral", 24),
    ("BIZ_LOAN_MORTGAGE_DEPOT", "Mortgage depot…", "Business screen depots tab: opens the loan picker for a depot loan on the selected owned depot", "neutral", 24),
    ("BIZ_LOAN_PICKER_TITLE", "New {kind}", "Loan picker title; kind = loan type name (e.g. Working-capital loan)", "neutral", 40),
    ("BIZ_LOAN_LIMIT_LINE", "The bank offers up to {limit} (minimum {min}, in steps of {step}).", "Loan picker: the current credit limit; all amounts are money", "neutral", 90),
    ("BIZ_LOAN_LIMIT_DEBT_CAP", "Up to {limit}: your total debt may not exceed 70% of company assets (minimum {min}, steps of {step}).", "Loan picker: the limit is set by the company debt cap", "neutral", 120),
    ("BIZ_LOAN_NO_OFFER", "The bank has no loan of this kind for you right now. Working capital needs a few months of freight income; a depot loan needs an owned depot without a loan.", "Loan picker: nothing on offer", "neutral", 170),
    ("BIZ_LOAN_AMOUNT", "Amount", C, "neutral", 16),
    ("BIZ_LOAN_STEP_DOWN", "−", "Loan picker: lower the amount by one step (minus sign)", "neutral", 3),
    ("BIZ_LOAN_STEP_UP", "+", "Loan picker: raise the amount by one step (plus sign)", "neutral", 3),
    ("BIZ_LOAN_PRESET_25", "25%", "Loan picker preset: a quarter of the limit", "neutral", 6),
    ("BIZ_LOAN_PRESET_50", "50%", "Loan picker preset: half of the limit", "neutral", 6),
    ("BIZ_LOAN_PRESET_MAX", "Max", "Loan picker preset: the whole limit", "neutral", 8),
    ("BIZ_LOAN_TERM", "Term", C, "neutral", 16),
    ("BIZ_LOAN_TERM_MONTHS", "{months} months · {apr}%", "Loan picker term button: months and the APR for that term (apr = decimal number)", "neutral", 24),
    ("BIZ_LOAN_PRINCIPAL", "Principal", C, "neutral", 20),
    ("BIZ_LOAN_APR", "Interest rate (APR)", C, "neutral", 24),
    ("BIZ_LOAN_EMI", "Monthly EMI", C, "neutral", 20),
    ("BIZ_LOAN_EMI_VALUE", "{amount} × {months}", "Loan picker: EMI amount times the number of monthly instalments", "neutral", 30),
    ("BIZ_LOAN_TOTAL_INTEREST", "Total interest", C, "neutral", 20),
    ("BIZ_LOAN_TOTAL_REPAYMENT", "Total repayment", C, "neutral", 20),
    ("BIZ_LOAN_CONFIRM", "Take loan", B, "neutral", 20),
    ("BIZ_LOAN_SELECT_TO_REPAY", "Select a loan to see its payoff. Paying early waives the interest still to come.", "Business screen finance tab hint", "neutral", 100),
    ("BIZ_LOAN_PAYOFF_QUOTE", "Pay off now: {payoff}. That waives about {saved} of future interest (about {months} months of the term left).", "Business screen finance tab: early payoff quote; payoff and saved are money", "neutral", 120),
    ("ERR_BIZ_DEBT_CAP", "Your company debt is at its cap: the bank will lend at most {amount}.", "Error: the company debt-to-assets cap limits the loan", "neutral", 80),
    ("ERR_BIZ_LOAN_MIN", "The smallest loan of this kind is {amount}.", "Error", "neutral", 60),
    ("ERR_BIZ_LOAN_STEP", "Loan amounts go in steps of {amount}.", "Error", "neutral", 60),
]
