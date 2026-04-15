# Healthcare & Insurance Questions (`hc` schema)

Connect: `docker exec -it pg-analytics psql -U analyst -d analytics`

---

## Basic

1. List all doctors and their specialization names.
2. Find all patients with blood type `'O+'`.
3. Show all appointments with status `'completed'` in the last 30 days.
4. Count how many insurance policies belong to each plan type (HMO, PPO, etc.).
5. List hospitals ordered by rating descending.

---

## Intermediate

6. Find the top 3 most-visited doctors by appointment count.
7. Calculate the average consultation fee by specialization.
8. Find patients who have active insurance coverage AND had an appointment in the last 6 months.
9. Which diagnoses (ICD codes) were recorded most frequently this year?
10. Show total claim amounts per patient, with their insurance plan name.
11. Find doctors with no appointments in the last 60 days.
12. Calculate the approval rate for claims per insurance plan.

---

## Advanced

13. Find patients whose total approved claim amount exceeds their policy's coverage limit.
14. For each hospital, calculate the average time between appointment booking and the actual appointment date.
15. Find patients with more than 3 different diagnoses in the past year — possible high-risk flag.
16. Calculate the claim rejection rate per insurance provider over the last 12 months, month by month.
17. Build a report: for each specialization, show number of doctors, total appointments, avg claim value.
18. Find patients who were prescribed a medication after every appointment (every visit resulted in a prescription).
19. Using a CTE, calculate how much each patient has paid out-of-pocket (total claims - approved amount).
20. Find the correlation pattern: do patients with higher deductible plans file fewer claims? (Group by plan deductible ranges and avg claim count.)
