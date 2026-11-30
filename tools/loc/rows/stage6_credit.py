"""Stage 6 follow-up: the bank's cash-credit (overdraft) line, bank recovery
and the protected first truck (business-economy §11).

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_credit.py
Row: (key, en, context, tone, max_length[, translator_note]).
"""

ROWS = [
    ("FIN_ACCOUNT_OVERDRAFT", "Overdraft", "Ledger account name: the bank's cash-credit line", "neutral", 24,
     "Bank cash-credit / overdraft facility (Indian banks: 'CC/OD account'). Use the usual banking word."),
    ("FIN_MEMO_OVERDRAFT_DRAWN", "Paid from the overdraft", "Ledger memo: a payment the bank honoured on credit", "neutral", 40),
    ("FIN_MEMO_OVERDRAFT_REPAID", "Overdraft repaid", "Ledger memo: income that paid back the overdraft", "neutral", 40),
    ("FIN_MEMO_OVERDRAFT_INTEREST", "Overdraft interest", "Ledger memo: daily interest on the overdraft", "neutral", 40),
    ("FIN_MEMO_OVERDRAFT_CONVERTED", "Overdraft converted to a term loan", "Ledger memo: the bank turned the part over the limit into a loan", "neutral", 48),

    ("GAR_CASH_OVERDRAFT", "Overdraft: {drawn} of {limit}", "Header in place of cash while the bank's credit line is in use; drawn and limit are money", "warning", 36),
    ("BIZ_STAT_OVERDRAFT", "Overdraft used", "Business screen KPI card caption", "neutral", 24),
    ("BIZ_OVERDRAFT_OF_LIMIT", "{drawn} / {limit}", "KPI value: overdraft drawn / sanctioned limit (money)", "neutral", 24),

    ("GAR_RESTRUCTURE_LOAN", "Restructure loan", "Button: ask the bank for a longer loan at a higher rate to clear overdue EMIs", "neutral", 28),
    ("GAR_SURRENDER_TRUCK", "Hand truck to the bank", "Danger button: give the truck to the bank to settle its loan", "urgent", 30),
    ("GAR_REPO_HELD", "The bank wants {plate} for unpaid EMIs. It will not take your truck without your say: pay the arrears, restructure the loan or hand the truck over.",
     "Garage note under a loan in default; plate = number plate", "warning", 170),
    ("GAR_CONFIRM_RESTRUCTURE_TITLE", "Restructure this loan?", "Confirm dialog title", "neutral", 40),
    ("GAR_CONFIRM_RESTRUCTURE_BODY", "The overdue instalments are added back to the loan. You keep the truck, but you pay for longer at a higher rate.",
     "Confirm dialog body for restructuring", "neutral", 150),
    ("GAR_CONFIRM_SURRENDER_TITLE", "Hand this truck to the bank?", "Confirm dialog title (danger)", "warning", 40),
    ("GAR_CONFIRM_SURRENDER_BODY", "The bank takes the truck and the loan is closed. You get nothing back for what you already paid. This cannot be undone.",
     "Confirm dialog body for surrendering a truck", "warning", 150),
    ("GAR_SURRENDER_YOU_RECEIVE", "You receive", "Confirm dialog row: money paid to the owner on surrender (always nothing)", "neutral", 24),
    ("GAR_RESTRUCTURE_ARREARS", "Overdue, added to loan", "Restructure dialog row: arrears that go back into the balance", "neutral", 28),
    ("GAR_RESTRUCTURE_EMI_NOW", "EMI now", "Restructure dialog row", "neutral", 20),
    ("GAR_RESTRUCTURE_EMI_NEW", "New EMI", "Restructure dialog row", "neutral", 20),
    ("GAR_RESTRUCTURE_MONTHS", "Months to pay", "Restructure dialog row", "neutral", 24),

    ("BIZ_ALERT_OVERDRAFT_OVER_LIMIT", "The overdraft is {drawn}, over its {limit} limit. Bring it down within {days_left} days or the bank turns the excess into a loan.",
     "Company alert", "warning", 150),
    ("BIZ_ALERT_OVERDRAFT_CONVERTED", "The bank turned {amount} of overdraft into a loan: {emi} a month for {months} months.", "Company alert", "warning", 110),
    ("BIZ_ALERT_EMI_MISSED", "EMI missed ({count}): {amount} is overdue.", "Company alert; count = missed instalments in a row", "warning", 70),
    ("BIZ_ALERT_REPOSSESSION_HELD", "The bank is holding {plate}'s loan in default. Pay, restructure or hand the truck over.", "Company alert", "urgent", 110),
    ("BIZ_ALERT_TRUCK_SOLD_BY_BANK", "The bank sold {plate} for {proceeds} to cover unpaid EMIs.", "Company alert", "urgent", 90),
    ("BIZ_ALERT_TRUCK_REPOSSESSED", "The bank took back {plate} for unpaid EMIs.", "Company alert", "urgent", 70),
    ("BIZ_ALERT_LOAN_RESTRUCTURED", "Loan restructured: {emi} a month for {months} months.", "Company alert", "neutral", 70),

    ("FIN_TOAST_OVERDRAFT_DRAWN", "Paid {amount} from the overdraft. Income pays it back first.", "HUD toast: cash ran out and the bank paid", "neutral", 80),
    ("FIN_TOAST_OVERDRAFT_OVER_LIMIT", "Overdraft over its limit: {days_left} days to bring it down.", "HUD toast", "warning", 70),
    ("FIN_TOAST_OVERDRAFT_CLEARED", "Overdraft repaid in full.", "HUD toast", "positive", 50),
    ("FIN_TOAST_OVERDRAFT_CONVERTED", "The bank turned {amount} of overdraft into a loan.", "HUD toast", "warning", 70),
    ("FIN_TOAST_EMI_MISSED", "EMI missed: {amount} overdue.", "HUD toast", "warning", 50),
    ("FIN_TOAST_REPOSSESSION_HELD", "The bank wants {plate}. Open the garage to decide.", "HUD toast", "urgent", 70),
    ("FIN_TOAST_TRUCK_SOLD_BY_BANK", "The bank sold {plate} to cover unpaid EMIs.", "HUD toast", "urgent", 70),
    ("FIN_TOAST_TRUCK_REPOSSESSED", "The bank took back {plate}.", "HUD toast", "urgent", 50),
    ("FIN_TOAST_LOAN_RESTRUCTURED", "Loan restructured: new EMI {emi}.", "HUD toast", "neutral", 50),
]
