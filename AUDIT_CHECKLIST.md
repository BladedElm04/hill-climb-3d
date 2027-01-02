# Checklist de auditoria — Hill Climb 3D

Este arquivo acompanha as correções da auditoria e separa implementação de validação no Godot. Uma implementação marcada como concluída ainda precisa de teste em runtime quando indicado.

## Correções visuais e de obstáculos

- [x] Reposicionar a placa de aviso para fora da linha das árvores, no acostamento esquerdo.
- [x] Deixar a placa vertical, sem inclinação lateral, e alinhar os postes individualmente ao barranco.
- [x] Corrigir a altura da placa considerando a queda real do acostamento lateral; antes, o cálculo somava a queda em vez de descontá-la.
- [x] Manter o texto da placa dentro da área útil da placa.
- [x] Remover completamente os cabos laterais da ponte; as laterais ficam abertas para preservar a mecânica de cair da ponte.
- [x] Desativar sombras individuais nas tábuas para evitar sombras/artefatos sobre a própria madeira.
- [x] Recriar a sombra distante como uma faixa translúcida no piso do vale, sem usar shadow caster que projete artefatos no deck.
- [x] Remover a malha auxiliar de sombra que provocou uma sombra gigante sobre o deck; priorizar a ausência do artefato.
- [x] Aproximar a placa do acostamento, de z=-9.2 para z=-7.2, para ficar mais visível da câmera.
- [x] Remover a árvore e os arbustos do lado esquerdo no segmento onde a placa de aviso é criada, evitando sobreposição visual.
- [x] Restaurar o collider cilíndrico original dos troncos, mantendo o tamanho visual atual.
- [x] Restaurar o filtro de colisão da implementação funcional (`collision_mask = 2`), que mantém a interação com o chassi do jipe.
- [x] Aumentar a frequência de geração de lama e água em trechos com inclinação moderada.
- [x] Elevar um pouco as superfícies de lama/água para reduzir z-fighting com a pista.
- [x] Permitir renderização da água pelos dois lados da malha.
- [ ] Testar no Godot a colisão cilíndrica e o filtro restaurado, verificando se o jipe volta a rampar corretamente.
- [x] Melhorar a variedade visual das pedras: substituir caixas/cilindros geométricos por cinco silhuetas orgânicas assimétricas, variar proporções e tons e usar mapeamento triplanar com normal mais suave.
- [ ] Validar no Godot a aparência das pedras e se as colisões acompanham as novas proporções.
- [ ] Confirmar visualmente que água e lama voltaram a aparecer e que não ficam sobrepostas à pista.
- [ ] Confirmar visualmente a faixa de sombra distante no vale e ajustar posição/largura se necessário.
- [ ] Confirmar que a vegetação não encobre a placa nas aproximações de ponte.

## Problemas críticos da auditoria

- [ ] C1 — Verificar e corrigir trechos de subida onde o jipe pode ficar preso; não alterar a física global sem teste manual.
- [ ] C2 — Validar troncos em velocidade baixa e alta, nas três faixas, e conferir se não arremessam o jipe de forma exagerada.
- [ ] C3 — Testar aproximação e entrada das pontes, incluindo troca de faixa com antecedência e indicação da faixa correta na placa.
- [ ] C4 — Testar os controles de faixa em um celular real.

## Outros itens importantes

- [ ] I2 — Confirmar que postes e objetos laterais acompanham corretamente a inclinação do barranco.
- [ ] I3 — Confirmar que as tábuas da ponte não apresentam anéis/artefatos de sombra.
- [ ] I4 — Confirmar a visibilidade das manchas de lama na carroceria, laterais, frente e traseira.
- [ ] I5 — Confirmar a visibilidade das gotas de chuva em diferentes condições de iluminação.
- [ ] Verificar se o carro encerra a partida corretamente após cair ao sair da ponte.
- [ ] Verificar se a inclinação lateral adquirida na ponte é bloqueada ao sair dela.

## Melhorias de desempenho e apresentação

- [x] Agrupar marcas de pneus em MultiMesh.
- [x] Separar o RNG do clima do RNG do terreno.
- [x] Remover código e variáveis sem uso identificados na auditoria.
- [x] Adicionar seleção de idioma English / Português e persistir a preferência.
- [ ] Criar relevo visual no vale sob as pontes.
- [ ] Medir FPS e draw calls na Intel Iris Xe.
- [ ] Testar em dispositivo Android real.
- [ ] Revisar a interface e a legibilidade dos menus em ambas as línguas.

## Validação final

- [ ] Abrir o projeto no Godot 4.8 e confirmar zero erros de parser.
- [ ] Fazer uma corrida de teste cobrindo lama, água, troncos, subida e ponte.
- [ ] Registrar capturas de tela dos itens visuais corrigidos.
