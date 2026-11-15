# FridgeCig Instagram queue


## Instagram scheduling

Instagram posts are published automatically by `~/Developer/insta-scheduler`.
When you make Instagram content (posts, carousels, reels, stories), also write a queue
file for it in this folder (`screenshots/marketing/queue/`) (format: `~/Developer/insta-scheduler/QUEUE_FORMAT.md`) and
run `~/Developer/insta-scheduler/bin/insta validate`. The Sunday-evening job runs
`insta push`; run it yourself if the user wants posts scheduled sooner.
