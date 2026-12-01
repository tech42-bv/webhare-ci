# webhare-ci

Tegen welke WebHare-versie de CI van onze modules test. Eén regel per productieserver in [`versions`](versions); een module test tegen de regel van de server waar hij draait.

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
    server: cms
    image: ${{ inputs.image }} # leeg bij een gewone run; gevuld bij een handmatige run tegen een volgende versie

- name: Run tests
  run: curl --fail --silent --show-error https://build.webhare.dev/ci/scripts/testmodule.sh | bash -s -- -w "${{ steps.image.outputs.image }}"
```

Een module die op meerdere servers draait gebruikt `server: all` en zet `fromJSON(...outputs.images)` in een matrix: één job zolang alle servers gelijk lopen, een job per versie zodra ze uiteenlopen.

## Een regel wijzigen

Verhoog een regel pas nadat die server zelf is geüpgraded. CI volgt productie: loopt CI voor, dan wordt code groen die op productie nog niet werkt. De volledige upgradeprocedure staat in de skill `webhare-upgrade`.

`bash test.sh` controleert het opzoekscript en het formaat van `versions`.
