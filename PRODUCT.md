# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users
Everyday people (planned App Store release) who want one place to record everything money-related: what they spend, what comes in, their budget, and money lent to or borrowed from friends. Used on iPhone (and iPad) in short sessions, often right after a purchase.

## Product Purpose
Messup records every money-wise event and answers the questions that follow: how am I doing this period, am I within budget, who owes whom. Success: logging takes seconds, and the period picture is clear at a glance.

## Positioning
Local-only and private: no account, no backend, data stays on the device (SwiftData). The AI assistant runs on-device (Apple Foundation Models), reads and changes records, and is given computed figures rather than asked to calculate.

## Operating Context
Tabs: Expenses, Income, Assistant, People (debts and IOUs), Settings. Capture paths: forms, quick add from text/photo/receipt, Siri/Shortcuts (`AddExpenseIntent`, `AddIncomeIntent`), dictation. Optional budget and weekly-summary notifications.

## Capabilities and Constraints
- Periods: week / month / year; balance = income − expenses + net debt cash flow; budget warning from 80 %, over above limit.
- Contacts optional (manual names work). AI controls appear only when the model is available.
- User-chosen currency; never hard-code a currency.
- iOS 27 minimum, SwiftUI, Liquid Glass from the system; iPhone, iPad, iPhone Duo via adaptive layout.
- Recurring expenses deliberately parked.

## Brand Commitments
- Name: Messup. Mascot (`logoPNG`) used rarely: launch screen and Settings header only. Its small green details are an accepted exception to the no-green rule.
- Mint accent is the only brand color; nothing in the UI is green. Warning orange and critical red are for states only.

## Evidence on Hand
No testimonials, reviews, or usage metrics exist; do not fabricate any. Debug sample data only (`SampleDataGenerator`).

## Product Principles
1. One place for every money event: expenses, income, budget, debts.
2. Capture in seconds; questions answered at a glance.
3. Private by design: on-device data and AI.
4. Never make the user do arithmetic.

## Accessibility & Inclusion
Dynamic Type up to accessibility sizes (cells restack, no fixed heights), Increase Contrast and Reduce Transparency supported, semantic colors for light/dark.
