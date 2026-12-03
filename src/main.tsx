import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { ErrorBoundary } from './components/ErrorBoundary.tsx'
import './index.css'
import './finsight-pwa.css'
import App from './App.tsx'
import { wakeApi } from './lib/apiFetch'

// Acorda a API (plano gratuito do Render) assim que o site abre.
void wakeApi()

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ErrorBoundary>
      <App />
    </ErrorBoundary>
  </StrictMode>,
)
