# webhare-ci

Tegen welke WebHare-versie de CI van onze modules test. Eén regel per productieserver in [`versions`](versions), met zijn naam, image en adres; een module test tegen de regel van de server waar hij draait.

Deze repo is publiek zodat workflows in zowel `tech42-bv` als `webwerf` hem kunnen gebruiken, en zodat iedereen de stand kan opvragen:

```bash
curl -fsS https://raw.githubusercontent.com/tech42-bv/webhare-ci/main/versions
```

## Gebruik in een workflow

```yaml
- name: Choose WebHare image
  id: image
  uses: tech42-bv/webhare-ci@main
  with:
    image: ${{ inputs.image }} # leeg bij een gewone run; gevuld bij een handmatige run tegen een volgende versie

- name: Run tests
  run: curl --fail --silent --show-error https://build.webhare.dev/ci/scripts/testmodule.sh | bash -s -- -w "${{ steps.image.outputs.image }}"
```

Op welke server de module draait, leest de action uit `servers.production` in de `.ci-flows.json` van de uitgecheckte module; de job heeft dus een checkout nodig vóór deze stap. Het adres moet bij een regel in `versions` horen (vergeleken op hostnaam), anders stopt de job. Noemt de module geen productieserver, dan geldt `cms` en zegt de annotatie "WebHare-versie" dat erbij. `o42 webhare ci-test` maakt dezelfde keuze. Een expliciete `server: <naam uit versions>` gaat voor.

Een module die op meerdere servers draait gebruikt `server: all` en zet `fromJSON(...outputs.images)` in een matrix: één job zolang alle servers gelijk lopen, een job per versie zodra ze uiteenlopen.

De action zet ook `WH_CI_ALTERNATEREGISTRY=ghcr.io/webhare/platform`, zodat `testmodule.sh` het image van de publieke ghcr-mirror haalt in plaats van Docker Hub, dat anonieme pulls per runner-IP afknijpt (`429 Too Many Requests`). Dat geldt alleen voor de job waarin de action draait: een matrix-workflow die het image in een aparte job kiest, zet die variabele zelf in de `env` van de testjob.

## De testjob van een module

Modules met één productieserver gebruiken de gedeelde testjob in plaats van eigen stappen, zodat een wijziging aan de job overal tegelijk landt:

```yaml
jobs:
  runtest:
    name: WebHare productie
    uses: tech42-bv/webhare-ci/.github/workflows/webhare-test.yml@main
    with:
      image: ${{ inputs.image }}
    secrets: inherit # alleen binnen tech42-bv; een webwerf-repo geeft MODULES_TOKEN expliciet mee
```

- De check heet dan "WebHare productie / test"; die naam hoort in de ruleset.
- Een push of PR die alleen markdown of `docs/` wijzigt, draait geen WebHare-testrun en is binnen seconden groen ([`changes/`](changes)). Een verplicht check met `paths-ignore` overslaan kan niet: dan rapporteert hij nooit en blijft de PR geblokkeerd.
- `module: <naam>` is nodig als de repo anders heet dan de module, zoals `techos-web` voor de module `techos`. Zonder die regel geldt de reponaam.
- `startup-check: false` zet de controle op mislukte runonce-scripts en ontbrekende modules uit.
- Een rode push naar de hoofdbranch komt in Slack (#ci in Tech_42, via de app Deep Thought) met het org-secret `SLACK_WEBHOOK_URL`. Alleen mislukte runs: een herstelmelding vraagt `actions: read`, dat de modules niet geven. Een repo zonder het secret krijgt geen melding.

## Een regel wijzigen

Verhoog een regel pas nadat die server zelf is geüpgraded. CI volgt productie: loopt CI voor, dan wordt code groen die op productie nog niet werkt. De volledige upgradeprocedure staat in de skill `webhare-upgrade`.

`bash test.sh` controleert het opzoekscript en het formaat van `versions`.
