# Gera linguagens.svg: linguagens dos repositorios publicos, ponderadas por commits (ultimo ano).
# Peso = commits no repositorio x fatia da linguagem no codigo dele.
# Projetos privados escolhidos: rode aqui no computador com -Privados "nome1","nome2" (lista completa).
# So o peso de cada linguagem, sem nome nem codigo, vai para .github/privados.json, que o robo diario soma.
# Requer o GitHub CLI (gh) com login. Funciona no PowerShell 5.1 e no 7.
param([string]$Usuario = 'jorbsondev', [string]$Saida = (Join-Path $PSScriptRoot '../../linguagens.svg'), [string[]]$Privados)
$arqPrivados = Join-Path $PSScriptRoot '../privados.json'

$q = 'query($u:String!){user(login:$u){id contributionsCollection{commitContributionsByRepository(maxRepositories:100){contributions{totalCount} repository{name isPrivate languages(first:20,orderBy:{field:SIZE,direction:DESC}){totalSize edges{size node{name color}}}}}}}}'
$json = gh api graphql -f "query=$q" -f "u=$Usuario"
if ($LASTEXITCODE -ne 0) { Write-Host 'ERRO: consulta ao GitHub falhou'; exit 1 }
$dados = ($json -join "`n") | ConvertFrom-Json

$peso = @{}; $cor = @{}; $pesoPriv = @{}
foreach ($r in $dados.data.user.contributionsCollection.commitContributionsByRepository) {
    $l = $r.repository.languages
    if ($r.repository.isPrivate -or $r.repository.name -eq $Usuario -or -not $l.totalSize) { continue }
    foreach ($e in $l.edges) {
        $peso[$e.node.name] += $r.contributions.totalCount * $e.size / $l.totalSize
        $cor[$e.node.name] = if ($e.node.color) { $e.node.color } else { '#8b949e' }
    }
}
if ($Privados) {
    # As contribuicoes demoram a mostrar projetos privados; aqui os commits sao contados direto no repositorio.
    $qp = 'query($u:String!,$n:String!,$i:ID!,$d:GitTimestamp!){repository(owner:$u,name:$n){languages(first:20){totalSize edges{size node{name color}}} defaultBranchRef{target{... on Commit{history(since:$d,author:{id:$i}){totalCount}}}}}}'
    $desde = (Get-Date).ToUniversalTime().AddYears(-1).ToString('yyyy-MM-ddTHH:mm:ssZ')
    foreach ($n in $Privados) {
        $json = gh api graphql -f "query=$qp" -f "u=$Usuario" -f "n=$n" -f "i=$($dados.data.user.id)" -f "d=$desde"
        if ($LASTEXITCODE -ne 0) { Write-Host "ERRO: nao consegui consultar $n"; exit 1 }
        $r = (($json -join "`n") | ConvertFrom-Json).data.repository
        $commits = $r.defaultBranchRef.target.history.totalCount
        if (-not $commits -or -not $r.languages.totalSize) { Write-Host "ERRO: sem commits ou codigo em $n"; exit 1 }
        foreach ($e in $r.languages.edges) {
            $pesoPriv[$e.node.name] += $commits * $e.size / $r.languages.totalSize
            if (-not $cor[$e.node.name]) { $cor[$e.node.name] = if ($e.node.color) { $e.node.color } else { '#8b949e' } }
        }
    }
    $lista = @($pesoPriv.Keys | Sort-Object | ForEach-Object { [ordered]@{ nome = $_; peso = [math]::Round($pesoPriv[$_], 4); cor = $cor[$_] } })
    [IO.File]::WriteAllText($arqPrivados, (ConvertTo-Json $lista) + "`n", (New-Object Text.UTF8Encoding $false))
}
$onde = 'reposit&#243;rios p&#250;blicos'
if (Test-Path -LiteralPath $arqPrivados) {
    foreach ($e in (Get-Content -LiteralPath $arqPrivados -Raw | ConvertFrom-Json)) {
        $peso[$e.nome] += $e.peso
        if (-not $cor[$e.nome]) { $cor[$e.nome] = $e.cor }
    }
    $onde = 'projetos p&#250;blicos e privados'
}
$total = ($peso.Values | Measure-Object -Sum).Sum
if (-not $total) { Write-Host 'Sem codigo publico; cartao mantido como esta.'; exit 0 }

$ordem = @($peso.GetEnumerator() | Sort-Object @{ Expression = 'Value'; Descending = $true }, Name)
$itens = @($ordem | Select-Object -First 5 | ForEach-Object { [pscustomobject]@{ Nome = $_.Name; Pct = 100 * $_.Value / $total; Cor = $cor[$_.Name] } })
if ($ordem.Count -gt 5) {
    $itens += [pscustomobject]@{ Nome = 'Outras'; Pct = 100 - ($itens | Measure-Object Pct -Sum).Sum; Cor = '#8b949e' }
}

$inv = [Globalization.CultureInfo]::InvariantCulture
$pt = [Globalization.CultureInfo]::GetCultureInfo('pt-BR')
$larg = 840; $margem = 28; $util = $larg - 2 * $margem
$barras = ''; $legenda = ''; $x = [double]$margem; $col = $util / $itens.Count; $i = 0
foreach ($it in $itens) {
    $w = $util * $it.Pct / 100
    $nome = [Security.SecurityElement]::Escape($it.Nome)
    $barras += '    <rect x="{0}" y="74" width="{1}" height="14" fill="{2}"/>' -f $x.ToString('0.##', $inv), $w.ToString('0.##', $inv), $it.Cor
    $barras += "`n"
    $lx = $margem + $i * $col
    $legenda += '  <circle cx="{0}" cy="118" r="6" fill="{1}"/><text x="{2}" y="123" class="n">{3}</text><text x="{2}" y="143" class="p">{4}%</text>' -f ($lx + 6).ToString('0.##', $inv), $it.Cor, ($lx + 20).ToString('0.##', $inv), $nome, $it.Pct.ToString('0.0', $pt)
    $legenda += "`n"
    $x += $w; $i++
}
$svg = @"
<svg xmlns="http://www.w3.org/2000/svg" width="$larg" height="166" viewBox="0 0 $larg 166" role="img" aria-label="Linguagens mais usadas por commits">
  <title>Linguagens mais usadas por commits</title>
  <style>text{font-family:'Segoe UI',Ubuntu,Helvetica,Arial,sans-serif}.t{font-size:18px;font-weight:600;fill:#58a6ff}.s{font-size:13px;fill:#8b949e}.n{font-size:14px;font-weight:600;fill:#e6edf3}.p{font-size:13px;fill:#8b949e}</style>
  <rect x="0.5" y="0.5" width="$($larg - 1)" height="165" rx="8" fill="#0d1117" stroke="#30363d"/>
  <text x="$margem" y="36" class="t">Linguagens mais usadas</text>
  <text x="$margem" y="57" class="s">Por commits em $onde, no &#250;ltimo ano</text>
  <clipPath id="b"><rect x="$margem" y="74" width="$util" height="14" rx="7"/></clipPath>
  <g clip-path="url(#b)">
$barras  </g>
$legenda</svg>
"@
[IO.File]::WriteAllText($Saida, $svg.Replace("`r`n", "`n") + "`n", (New-Object Text.UTF8Encoding $false))
$itens | ForEach-Object { '{0}: {1}%' -f $_.Nome, $_.Pct.ToString('0.0', $pt) }
