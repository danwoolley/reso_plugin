# Apache ECharts

`echarts.min.js` is [Apache ECharts](https://echarts.apache.org) 6.1.0, from the npm package
`echarts@6.1.0` (`dist/echarts.min.js`), under the Apache License 2.0 (see `LICENSE` and `NOTICE`).
`reso-plugin chart` writes it into each chart page, so charts open offline.

SHA-256: `b66b25aeb4df84e33199dc21694014d336d222cbd9deb0e5a7c14bd6aa0d0fd0`

To update: `npm pack echarts@<version>`, copy `package/dist/echarts.min.js`, `LICENSE` and
`NOTICE` here, and update the version and checksum above and in `lib/reso_cli/chart_page.rb`.
