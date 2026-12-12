# Builds the article pages. Run from anywhere:  powershell -ExecutionPolicy Bypass -File _src\build.ps1
# Reads _src\posts\*.html (a few "key: value" lines, a line with ---, then the article HTML),
# wraps each in _src\post.html with the shared head, header and footer, and writes
#   blog\<slug>\index.html, blog\index.html and sitemap.xml.
# The homepage (index.html) and privacy.html are NOT built by this script.
# GitHub Pages does not publish folders that start with an underscore, so _src stays private to the repo.
$ErrorActionPreference = 'Stop'
$src  = $PSScriptRoot
$root = Split-Path -Parent $src
$site = 'https://johnsanchezgeicoinsuranceagent.com'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$inv  = [Globalization.CultureInfo]::InvariantCulture

function Read-Text([string]$path) { return [IO.File]::ReadAllText($path, $utf8) }
function Write-Text([string]$path, [string]$text) {
  $dir = Split-Path -Parent $path
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
  [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}
function Expand-Template([string]$text, [hashtable]$map) {
  foreach ($k in $map.Keys) { $text = $text.Replace('{{' + $k + '}}', [string]$map[$k]) }
  return $text
}
function ConvertTo-Attr([string]$s) { return $s.Replace('&', '&amp;').Replace('"', '&quot;').Replace('<', '&lt;') }
function ConvertTo-JsonText([string]$s) { return $s.Replace('&amp;', '&').Replace('\', '\\').Replace('"', '\"') }
function ConvertTo-Plain([string]$s) { return ([regex]::Replace($s, '<[^>]+>', '')).Replace('&nbsp;', ' ').Replace('&rarr;', '').Trim() }

$head   = Read-Text (Join-Path $src 'partials\head.html')
$header = Read-Text (Join-Path $src 'partials\header.html')
$footer = Read-Text (Join-Path $src 'partials\footer.html')
$partners = Read-Text (Join-Path $src 'partials\partners.html')
$postT  = Read-Text (Join-Path $src 'post.html')
$indexT = Read-Text (Join-Path $src 'blog-index.html')

# ---- read the posts
$posts = @()
foreach ($f in Get-ChildItem (Join-Path $src 'posts') -Filter *.html) {
  $raw = (Read-Text $f.FullName).Replace("`r`n", "`n")
  $cut = $raw.IndexOf("`n---`n")
  if ($cut -lt 0) { throw "No --- line in $($f.Name)" }
  $meta = @{}
  foreach ($line in $raw.Substring(0, $cut).Split("`n")) {
    $i = $line.IndexOf(':')
    if ($i -gt 0) { $meta[$line.Substring(0, $i).Trim()] = $line.Substring($i + 1).Trim() }
  }
  foreach ($need in 'slug','order','title','h1','description','lede','tag','card','crumb','published','updated','readtime') {
    if (-not $meta.ContainsKey($need)) { throw "$($f.Name) is missing '$need'" }
  }
  $meta['body'] = $raw.Substring($cut + 5).TrimEnd()
  $meta['url']  = "$site/blog/$($meta.slug)/"
  $posts += ,$meta
}
$posts = @($posts | Sort-Object { [int]$_.order })

function Get-Card($p) {
  return "        <a class=""card"" href=""/blog/$($p.slug)/""><span class=""tag"">$($p.tag)</span><b>$($p.h1)</b><span class=""d"">$($p.card)</span><span class=""go"">Read the article &rarr;</span></a>"
}

$author = '{"@type":"Person","name":"John Sanchez","jobTitle":"GEICO Insurance Agent","url":"' + $site + '/","sameAs":["https://www.facebook.com/geicojohn","https://www.instagram.com/localdenvergeico/"]}'
$publisher = '{"@type":"Organization","name":"John Sanchez - GEICO Insurance Agent","url":"' + $site + '/","logo":{"@type":"ImageObject","url":"' + $site + '/icon-512.png"}}'

# ---- one page per post
foreach ($p in $posts) {
  $updatedText = [datetime]::ParseExact($p.updated, 'yyyy-MM-dd', $inv).ToString('MMMM d, yyyy', $inv)
  $jsonld = '{"@context":"https://schema.org","@graph":[' +
    '{"@type":"BlogPosting","headline":"' + (ConvertTo-JsonText $p.h1) + '","description":"' + (ConvertTo-JsonText $p.description) + '","datePublished":"' + $p.published + '","dateModified":"' + $p.updated + '","mainEntityOfPage":"' + $p.url + '","image":"' + $site + '/images/og.jpg","author":' + $author + ',"publisher":' + $publisher + '},' +
    '{"@type":"BreadcrumbList","itemListElement":[{"@type":"ListItem","position":1,"name":"Home","item":"' + $site + '/"},{"@type":"ListItem","position":2,"name":"Articles","item":"' + $site + '/blog/"},{"@type":"ListItem","position":3,"name":"' + (ConvertTo-JsonText $p.crumb) + '","item":"' + $p.url + '"}]}' +
    ']}'
  $h = Expand-Template $head @{ title = (ConvertTo-Attr $p.title); description = (ConvertTo-Attr $p.description); canonical = $p.url; ogtype = 'article'; jsonld = $jsonld }
  $related = (@($posts | Where-Object { $_.slug -ne $p.slug } | ForEach-Object { Get-Card $_ }) -join "`n")
  $page = Expand-Template $postT @{
    head = $h.TrimEnd(); header = $header.TrimEnd(); footer = $footer.TrimEnd()
    crumb = $p.crumb; h1 = $p.h1; lede = $p.lede; updated = $p.updated; updatedText = $updatedText
    readtime = $p.readtime; body = $p.body; related = $related
  }
  Write-Text (Join-Path $root "blog\$($p.slug)\index.html") $page
  Write-Output "built blog/$($p.slug)/"
}

# ---- stand-alone pages (_srcpages*.html): path, title, description, crumb, schema, then --- and the HTML for <main>
$pages = @()
if (Test-Path (Join-Path $src 'pages')) {
  $pageT = Read-Text (Join-Path $src 'page.html')
  foreach ($f in Get-ChildItem (Join-Path $src 'pages') -Filter *.html) {
    $raw = (Read-Text $f.FullName).Replace("`r`n", "`n")
    $cut = $raw.IndexOf("`n---`n")
    if ($cut -lt 0) { throw "No --- line in $($f.Name)" }
    $m = @{}
    foreach ($line in $raw.Substring(0, $cut).Split("`n")) {
      $i = $line.IndexOf(':')
      if ($i -gt 0) { $m[$line.Substring(0, $i).Trim()] = $line.Substring($i + 1).Trim() }
    }
    foreach ($need in 'path','title','description','crumb','schema') { if (-not $m.ContainsKey($need)) { throw "$($f.Name) is missing '$need'" } }
    $url = "$site/$($m.path)/"
    $json = '{"@context":"https://schema.org","@graph":[{"@type":"' + $m.schema + '","name":"' + (ConvertTo-JsonText $m.title) + '","url":"' + $url + '"},{"@type":"BreadcrumbList","itemListElement":[{"@type":"ListItem","position":1,"name":"Home","item":"' + $site + '/"},{"@type":"ListItem","position":2,"name":"' + (ConvertTo-JsonText $m.crumb) + '","item":"' + $url + '"}]}]}'
    # Questions written as <details><summary>Q</summary><p>A</p></details> on the page are also listed in the page's schema.
    $pageBody = $raw.Substring($cut + 5).TrimEnd()
    $qa = @()
    foreach ($mm in [regex]::Matches($pageBody, '<details><summary>(.*?)</summary><p>(.*?)</p></details>')) {
      $qa += '{"@type":"Question","name":"' + (ConvertTo-JsonText (ConvertTo-Plain $mm.Groups[1].Value)) + '","acceptedAnswer":{"@type":"Answer","text":"' + (ConvertTo-JsonText (ConvertTo-Plain $mm.Groups[2].Value)) + '"}}'
    }
    if ($qa.Count) { $json = $json.Substring(0, $json.Length - 2) + ',{"@type":"FAQPage","mainEntity":[' + ($qa -join ',') + ']}]}' }
    $h = Expand-Template $head @{ title = (ConvertTo-Attr $m.title); description = (ConvertTo-Attr $m.description); canonical = $url; ogtype = 'website'; jsonld = $json }
    $page = Expand-Template $pageT @{ head = $h.TrimEnd(); header = $header.TrimEnd(); footer = $footer.TrimEnd(); body = $pageBody }
    Write-Text (Join-Path (Join-Path $root $m.path) 'index.html') $page
    $pages += $url
    Write-Output "built $($m.path)/"
  }
}

# ---- product pages (_src\products\*.html) and the /insurance/ hub
# keys: slug, order, name, h1, title, description, lede, cta (quote or contact), product (name the contact form preselects), ctaline, card
$products = @()
if (Test-Path (Join-Path $src 'products')) {
  $prodT = Read-Text (Join-Path $src 'product.html')
  $hubT  = Read-Text (Join-Path $src 'insurance-index.html')
  foreach ($f in Get-ChildItem (Join-Path $src 'products') -Filter *.html) {
    $raw = (Read-Text $f.FullName).Replace("`r`n", "`n")
    $cut = $raw.IndexOf("`n---`n")
    if ($cut -lt 0) { throw "No --- line in $($f.Name)" }
    $m = @{}
    foreach ($line in $raw.Substring(0, $cut).Split("`n")) {
      $i = $line.IndexOf(':')
      if ($i -gt 0) { $m[$line.Substring(0, $i).Trim()] = $line.Substring($i + 1).Trim() }
    }
    foreach ($need in 'slug','order','name','h1','title','description','lede','cta','product','ctaline','card') { if (-not $m.ContainsKey($need)) { throw "$($f.Name) is missing '$need'" } }
    $m['body'] = $raw.Substring($cut + 5).TrimEnd()
    $m['url']  = "$site/insurance/$($m.slug)/"
    if ($m.cta -eq 'quote') { $m['button'] = '<a class="btn lime" href="/#top">Start my quote &rarr;</a>' }
    else { $m['button'] = '<a class="btn lime" href="/contact/?product=' + [uri]::EscapeDataString($m.product) + '">Request a quote &rarr;</a>' }
    $products += ,$m
  }
  $products = @($products | Sort-Object { [int]$_.order })
  foreach ($p in $products) {
    $json = '{"@context":"https://schema.org","@graph":[{"@type":"WebPage","name":"' + (ConvertTo-JsonText $p.title) + '","description":"' + (ConvertTo-JsonText $p.description) + '","url":"' + $p.url + '"},{"@type":"BreadcrumbList","itemListElement":[{"@type":"ListItem","position":1,"name":"Home","item":"' + $site + '/"},{"@type":"ListItem","position":2,"name":"Insurance","item":"' + $site + '/insurance/"},{"@type":"ListItem","position":3,"name":"' + (ConvertTo-JsonText $p.name) + '","item":"' + $p.url + '"}]}]}'
    $h = Expand-Template $head @{ title = (ConvertTo-Attr $p.title); description = (ConvertTo-Attr $p.description); canonical = $p.url; ogtype = 'website'; jsonld = $json }
    $others = (@($products | Where-Object { $_.slug -ne $p.slug } | ForEach-Object { '        <a class="chip" href="/insurance/' + $_.slug + '/">' + $_.name + '</a>' }) -join "`n")
    $page = Expand-Template $prodT @{ head = $h.TrimEnd(); header = $header.TrimEnd(); footer = $footer.TrimEnd(); partners = $partners.TrimEnd(); name = $p.name; h1 = $p.h1; lede = $p.lede; button = $p.button; ctaline = $p.ctaline; body = $p.body; others = $others }
    Write-Text (Join-Path (Join-Path $root "insurance\$($p.slug)") 'index.html') $page
    $pages += $p.url
    Write-Output "built insurance/$($p.slug)/"
  }
  $hTitle = 'Insurance We Offer | John Sanchez - GEICO Insurance Agent'
  $hDesc  = 'Auto, home, renters, condo, motorcycle, RV, boat, umbrella and more from the GEICO Exclusive Agency of John Sanchez. See what each policy covers.'
  $n = 0; $li = @()
  foreach ($p in $products) { $n++; $li += '{"@type":"ListItem","position":' + $n + ',"url":"' + $p.url + '","name":"' + (ConvertTo-JsonText $p.name) + '"}' }
  $json = '{"@context":"https://schema.org","@graph":[{"@type":"CollectionPage","name":"' + $hTitle + '","url":"' + $site + '/insurance/"},{"@type":"ItemList","itemListElement":[' + ($li -join ',') + ']},{"@type":"BreadcrumbList","itemListElement":[{"@type":"ListItem","position":1,"name":"Home","item":"' + $site + '/"},{"@type":"ListItem","position":2,"name":"Insurance","item":"' + $site + '/insurance/"}]}]}'
  $h = Expand-Template $head @{ title = (ConvertTo-Attr $hTitle); description = (ConvertTo-Attr $hDesc); canonical = "$site/insurance/"; ogtype = 'website'; jsonld = $json }
  $cards = (@($products | ForEach-Object { '        <a class="card" href="/insurance/' + $_.slug + '/"><b>' + $_.name + '</b><span class="d">' + $_.card + '</span><span class="go">See coverage &rarr;</span></a>' }) -join "`n")
  $page = Expand-Template $hubT @{ head = $h.TrimEnd(); header = $header.TrimEnd(); footer = $footer.TrimEnd(); partners = $partners.TrimEnd(); cards = $cards }
  Write-Text (Join-Path $root 'insurance\index.html') $page
  $pages = @("$site/insurance/") + $pages
  Write-Output 'built insurance/'
}

# ---- the Articles page
$iTitle = 'GEICO Insurance Articles | John Sanchez - GEICO Insurance Agent'
$iDesc  = 'Plain answers about GEICO insurance from a local GEICO agent: ratings, discounts in Colorado, and how GEICO compares.'
$items = @(); $n = 0
foreach ($p in $posts) { $n++; $items += '{"@type":"ListItem","position":' + $n + ',"url":"' + $p.url + '","name":"' + (ConvertTo-JsonText $p.h1) + '"}' }
$iJson = '{"@context":"https://schema.org","@graph":[{"@type":"Blog","name":"GEICO insurance articles","url":"' + $site + '/blog/","publisher":' + $publisher + '},{"@type":"ItemList","itemListElement":[' + ($items -join ',') + ']},{"@type":"BreadcrumbList","itemListElement":[{"@type":"ListItem","position":1,"name":"Home","item":"' + $site + '/"},{"@type":"ListItem","position":2,"name":"Articles","item":"' + $site + '/blog/"}]}]}'
$h = Expand-Template $head @{ title = (ConvertTo-Attr $iTitle); description = (ConvertTo-Attr $iDesc); canonical = "$site/blog/"; ogtype = 'website'; jsonld = $iJson }
$page = Expand-Template $indexT @{ head = $h.TrimEnd(); header = $header.TrimEnd(); footer = $footer.TrimEnd(); cards = (@($posts | ForEach-Object { Get-Card $_ }) -join "`n") }
Write-Text (Join-Path $root 'blog\index.html') $page
Write-Output 'built blog/'

# ---- sitemap (homepage, Articles page, every post; privacy.html is noindex and stays out)
$latest = ($posts | ForEach-Object { $_.updated } | Sort-Object | Select-Object -Last 1)
$sm = @('<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">')
$sm += "  <url><loc>$site/</loc><lastmod>$latest</lastmod></url>"
$sm += "  <url><loc>$site/blog/</loc><lastmod>$latest</lastmod></url>"
foreach ($u in $pages) { $sm += "  <url><loc>$u</loc><lastmod>$latest</lastmod></url>" }
foreach ($p in $posts) { $sm += "  <url><loc>$($p.url)</loc><lastmod>$($p.updated)</lastmod></url>" }
$sm += '</urlset>'
Write-Text (Join-Path $root 'sitemap.xml') (($sm -join "`n") + "`n")
Write-Output 'built sitemap.xml'

# ---- safety check: the built pages must not mention SR-22 or link to the Sierra site
$bad = @()
foreach ($f in Get-ChildItem $root -Recurse -Include *.html, *.xml, *.txt, *.css | Where-Object { $_.FullName -notmatch '\\(_src|\.git|images)\\' }) {
  $t = Read-Text $f.FullName
  if ($t -match '(?i)sr[\s-]?22') { $bad += "SR-22 mention: $($f.FullName)" }
  if ($t -match '(?i)https?://[^"''\s]*sierrainsurance') { $bad += "Sierra link: $($f.FullName)" }
  if ($t -match '\{\{[a-zA-Z]+\}\}') { $bad += "Unfilled placeholder: $($f.FullName)" }
}
if ($bad.Count) { $bad | ForEach-Object { Write-Output "CHECK FAILED  $_" }; exit 1 } else { Write-Output 'checks passed: no SR-22, no Sierra links, no unfilled placeholders' }
