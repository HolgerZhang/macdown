// 图表只替换自己的代码块，保留文档里的相邻内容和解析失败的源代码。
window.macDownDiagrams = (async function () {
  const viz = window.Viz?.instance?.();
  if (window.mermaid?.initialize) {
    mermaid.initialize({
      startOnLoad: false,
      theme: window.macDownDark ? 'dark' : 'default',
      securityLevel: 'strict',
      suppressErrorRendering: true,
      flowchart: { htmlLabels: false, useMaxWidth: true }
    });
  }

  const blocks = [...document.querySelectorAll('pre > code[class*="language-"]')];
  await Promise.all(blocks.map(async (code, index) => {
    const language = [...code.classList].find(name => name.startsWith('language-'))?.slice(9);
    const source = code.textContent;
    let svg, container;
    try {
      if (language === 'mermaid' && window.mermaid?.render) {
        const id = 'macdown-mermaid-' + index;
        container = document.createElement('div');
        container.style.cssText = 'position:absolute;visibility:hidden;pointer-events:none';
        document.body.appendChild(container);
        const result = await mermaid.render(id, source, container);
        svg = new DOMParser().parseFromString(result.svg, 'image/svg+xml').documentElement;
        if (svg.localName !== 'svg') return;
        const box = svg.viewBox.baseVal;
        if (box.width && box.height) {
          svg.setAttribute('width', box.width);
          svg.setAttribute('height', box.height);
        }
      } else if (viz && Viz.engines.includes(language)) {
        svg = (await viz).renderSVGElement(source, { engine: language });
      } else {
        return;
      }

      // 作为图片显示，SVG 中的脚本和交互节点不进入文档 DOM。
      const image = new Image();
      image.className = 'macdown-diagram';
      image.alt = language;
      const data = new XMLSerializer().serializeToString(svg);
      image.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(data);
      await image.decode();
      const pre = code.parentElement;
      (pre.closest('.code-toolbar') || pre).replaceWith(image);
    } catch (error) {
      console.warn('MacDown diagram:', language, error.message);
    } finally {
      container?.remove();
    }
  }));
})();
