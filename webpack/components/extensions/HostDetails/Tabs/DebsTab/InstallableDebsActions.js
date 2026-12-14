import { API_OPERATIONS, get } from 'foremanReact/redux/API';
import katelloApi from '../../../../../services/api';
import { hostInstallableDebsKey } from './InstallableDebsConstants';

export const getHostInstallableDebs = (hostId, params) => get({
  type: API_OPERATIONS.GET,
  key: hostInstallableDebsKey(hostId),
  url: katelloApi.getApiUrl('/debs'),
  params: {
    ...params,
    host_id: hostId,
    packages_restrict_not_installed: true,
    packages_restrict_applicable: false,
  },
});
export default getHostInstallableDebs;

