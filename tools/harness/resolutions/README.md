# resolutions corpus
One markdown file per certified conflict resolution, named YYYYMMDD-<stack-sha>.md:
the conflict, the chosen resolution, and WHY (the reasoning a future rebase cannot
recover from code). Gap-handler bundles draft these; only human-audited ones are
committed here. The gap handler feeds them (newest first) into conflict prompts as
precedent, which is how the hundredth conflict becomes cheaper than the first.
