import ReactDOM from 'react-dom/client';
import {QueryClient,QueryClientProvider} from '@tanstack/react-query';
import {createBrowserRouter,RouterProvider} from 'react-router-dom';
import {ExposureProgressPreview} from '../workspace/ExposureProgressPreview';
import '../style.css';
import '../workspace/workspace.css';
if(import.meta.env.DEV)ReactDOM.createRoot(document.getElementById('root')!).render(<QueryClientProvider client={new QueryClient()}><RouterProvider router={createBrowserRouter([{path:"*",element:<ExposureProgressPreview/>}])}/></QueryClientProvider>);
