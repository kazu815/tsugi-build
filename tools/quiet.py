"""The simulated device's own services no test needs, as options for `simctl boot`."""
import pathlib, plistlib, sys

UNNEEDED = """maild homed sharingd ScreenTimeAgent photoanalysisd mediaanalysisd healthd assistantd siriknowledged siriactionsd
suggestd searchd spotlightknowledged spotlightknowledged.updater corespotlightd duetexpertd biomed biomesyncd intelligenceplatformd intelligencecontextd modelcatalogd
generativeexperiencesd modelmanagerd knowledgeconstructiond proactived newsd weatherd stocksd remindd calaccessd dataaccessd
passd wcd nanoregistryd cloudd bird itunesstored appstored storekitd translationd routined navd findmydeviced searchpartyd gamed
familycircled financed tipsd amsengagementd NewsScoringService apsd axassetsd chronod PosterBoard diagnosticextensionsd ReportCrash""".split()
seen = set()
for folder in ("System/Library/LaunchDaemons", "System/Library/LaunchAgents"):
    for f in sorted(pathlib.Path(sys.argv[1], folder).glob("*.plist")):
        try: job = plistlib.loads(f.read_bytes())
        except Exception: continue
        program = job.get("Program") or (job.get("ProgramArguments") or [""])[0]
        if program.rsplit("/", 1)[-1] in UNNEEDED and job.get("Label") and job["Label"] not in seen:
            seen.add(job["Label"]); print("--disabledJob=" + job["Label"])
